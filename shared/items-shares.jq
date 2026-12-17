# The view's items (plugin:smb-shares): every computer found, its shares once
# it has been opened, and any share mounted from a computer that announces
# nothing -- what there is to pick from.
#
# Needs $hosts, $expanded, $shares ({address: [share, ...]}) and $mounted
# ([{server, share, uri}]). This plugin has no section, so none of it adds a
# row to the sidebar; it is reached by the Network row there, or by typing
# plugin:smb-shares in the path bar.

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

[ ($hosts | sort_by(.name | ascii_downcase))[] as $h
  | ({ id: ("host:" + $h.address),
       name: $h.name,
       icon: "peer",
       subtitle: (if (($h.hostname // "") != "")
                     and (($h.hostname | ascii_downcase) != ($h.address | ascii_downcase))
                  then $h.hostname else "Computer" end),
       details: [["Server", $h.address], ["Shares", (($shares[$h.address] // []) | length)]],
       open: { run: ["./expand", $h.address] } },
     (if isExpanded($h)
      then (($shares[$h.address] // [])[] as $share | shareRow($h; $share))
      else empty end)) ]

# A share mounted from a computer that isn't listed above (it says nothing over
# mDNS, and the config file doesn't name it), so a mount is never out of reach.
+ [ $mounted[] as $m
    | ($hosts | map(select(any(serverNames(.)[]; . == ($m.server | ascii_downcase))))) as $owners
    | if any($owners[]; isListed(.; $m.share)) then empty
      else { id: ("smb://" + $m.server + "/" + $m.share),
             name: $m.share,
             icon: "drive",
             subtitle: $m.server,
             details: [["Server", $m.server], ["Share", $m.share], ["State", "mounted"]],
             open: { mount: $m.uri } }
      end ]

# One row each, however a share was reached.
| reduce .[] as $item ([]; if any(.[]; .id == $item.id) then . else . + [$item] end)
| { items: . }
