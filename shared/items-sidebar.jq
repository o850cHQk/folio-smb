# The SMB section of the sidebar: the row that opens the list of computers,
# then the shares mounted now, each with the button (or the row) that unmounts
# it.
#
# Only mounted shares are listed. A share nobody has mounted lives in the view
# (plugin:smb-shares), which the Network row opens, so the sidebar holds the
# shares in use rather than every folder the computers happen to offer.
#
# Needs $mounted: [{server, share, uri}], and $inline: whether Folio draws a
# row's trailing button (the locally patched build) or not.

def unmountRow($id; $name; $server; $share; $uri):
    { id: ("unmount:" + $id),
      name: ("Unmount " + $share),
      icon: "icons/unmount.svg",
      subtitle: $name,
      details: [["Server", $server], ["Share", $share]],
      open: { run: ["./unmount", $uri] } };

# The *text* and *busy* take the item's name for %1, as Folio fills them in.
def unmountButton($uri):
    { button: { glyph: "eject",
                text: "Unmount %1",
                busy: "Unmounting %1…",
                command: ["./unmount", $uri] } };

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
         open: { mount: $m.uri } }
       + (if $inline then unmountButton($m.uri) else {} end)),
      (if $inline then empty
       else unmountRow(($m.server + "/" + $m.share); $m.server; $m.server; $m.share; $m.uri) end) ]

| reduce .[] as $item ([]; if any(.[]; .id == $item.id) then . else . + [$item] end)
| { items: . }
