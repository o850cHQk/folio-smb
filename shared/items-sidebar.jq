# The SMB section of the sidebar: the row that opens the list of computers,
# then the shares mounted now, each followed by the row that unmounts it.
#
# Only mounted shares are listed. A share nobody has mounted lives in the view
# (plugin:smb-shares), which the Network row opens, so the sidebar holds the
# shares in use rather than every folder the computers happen to offer.
#
# Needs $mounted: [{server, share, uri}].

def unmountRow($id; $name; $server; $share; $uri):
    { id: ("unmount:" + $id),
      name: ("Unmount " + $share),
      icon: "icons/unmount.svg",
      subtitle: $name,
      details: [["Server", $server], ["Share", $share]],
      open: { run: ["./unmount", $uri] } };

[ { id: "network",
    name: "Network",
    icon: "icons/network.svg",
    subtitle: "Computers sharing files",
    details: [["Mounted", ($mounted | length)]],
    open: { path: "plugin:smb-shares" } } ]

+ [ $mounted | sort_by([(.server | ascii_downcase), (.share | ascii_downcase)])[] as $m
    | ({ id: ("smb://" + $m.server + "/" + $m.share),
         name: $m.share,
         icon: "drive",
         subtitle: $m.server,
         details: [["Server", $m.server], ["Share", $m.share], ["State", "mounted"]],
         open: { mount: $m.uri } },
       unmountRow(($m.server + "/" + $m.share); $m.server; $m.server; $m.share; $m.uri)) ]

| reduce .[] as $item ([]; if any(.[]; .id == $item.id) then . else . + [$item] end)
| { items: . }
