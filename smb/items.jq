# The items of the SMB section, worked out from what the poll gathered:
# $hosts (the computers found), $expanded (the addresses opened in the
# sidebar), $shares ({address: [share, ...]}) and $mounted (what is mounted,
# as [{server, share, uri}]).
#
# Each computer is a row that runs `expand`, which lists its shares and shows
# them under it. Each share is a row that mounts it through GVfs and goes in,
# and while it's mounted a second row unmounts it: Folio's plugin interface has
# no button of its own on a sidebar row, so the eject is a row.

# The names a computer answers to: its address, what mDNS gave, and the name
# the config file gives it.
def serverNames($h):
    [($h.address // ""), ($h.hostname // ""), ($h.name // "")]
    | map(select(length > 0) | ascii_downcase);

# The mounts of one share of one computer, under any of the names it goes by:
# a share mounted as `nas.local` is the same share when found by its address.
def mountsOf($h; $share):
    ($share | ascii_downcase) as $wanted
    | serverNames($h) as $servers
    | [$mounted[]
       | select((.share | ascii_downcase) == $wanted)
       | select(.server as $server | any($servers[]; . == $server))];

def isExpanded($h): ($expanded | index($h.address // "")) != null;

def isListed($h; $share):
    isExpanded($h)
    and ((($shares[$h.address] // []) | map(ascii_downcase) | index($share | ascii_downcase)) != null);

def shareRow($h; $share):
    mountsOf($h; $share) as $mounts
    | { id: ("smb://" + $h.address + "/" + $share),
        name: $share,
        icon: (if ($mounts | length) > 0 then "drive" else "folder" end),
        subtitle: $h.name,
        details: [["Server", $h.address], ["Share", $share],
                  ["State", (if ($mounts | length) > 0 then "mounted" else "not mounted" end)]],
        open: { mount: ("smb://" + $h.address + "/" + $share + "/") } };

def unmountRow($id; $name; $server; $share; $uri):
    { id: ("unmount:" + $id),
      name: ("Unmount " + $share),
      icon: "unmount.svg",
      subtitle: $name,
      details: [["Server", $server], ["Share", $share]],
      open: { run: ["./unmount", $uri] } };

[
    $hosts[] as $h
    | ({ id: ("host:" + $h.address),
         name: $h.name,
         icon: "peer",
         subtitle: (if (($h.hostname // "") != "")
                       and (($h.hostname | ascii_downcase) != ($h.address | ascii_downcase))
                    then $h.hostname else "Computer" end),
         details: [["Server", $h.address]],
         open: { run: ["./expand", $h.address] } },
       (if isExpanded($h)
        then (($shares[$h.address] // [])[] as $share
              | shareRow($h; $share),
                (mountsOf($h; $share) as $mounts
                 | if ($mounts | length) > 0
                   then unmountRow(($h.address + "/" + $share); $h.name; $h.address; $share; $mounts[0].uri)
                   else empty end))
        else empty end))
]

# Shares mounted from a computer that isn't listed above (it announces nothing
# over mDNS, or isn't open), so a mount is never out of reach.
+ [
    $mounted[] as $m
    | ($hosts | map(select(any(serverNames(.)[]; . == ($m.server | ascii_downcase))))) as $owners
    | if any($owners[]; isListed(.; $m.share)) then empty
      else ({ id: ("smb://" + $m.server + "/" + $m.share),
              name: $m.share,
              icon: "drive",
              subtitle: $m.server,
              details: [["Server", $m.server], ["Share", $m.share], ["State", "mounted"]],
              open: { mount: $m.uri } },
            unmountRow(($m.server + "/" + $m.share); $m.server; $m.server; $m.share; $m.uri))
      end
]

# One row each, however a share was reached.
| reduce .[] as $item ([]; if any(.[]; .id == $item.id) then . else . + [$item] end)
| { items: . }
