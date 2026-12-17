# folio-smb: SMB shares in Folio

A plugin for [Folio](https://github.com/omacom/folio), Omarchy's file manager.
The sidebar's **SMB** section holds the shares mounted now, under a **Network**
row that opens the list of computers sharing files. From there you pick a
share by name — the same list Nautilus showed, asked of the computer itself —
and it mounts through GVfs and opens.

```
SMB
  Network           <- the entry: the computers, and what they share
  data              <- a share mounted now, drawn as a drive
  Unmount data      <- its eject row
  tech
  Unmount tech
```

A share nobody has mounted yet isn't in this section at all: it lives in the
list the Network row opens, in the main pane, so the sidebar holds the shares
in use rather than every folder the computers happen to offer. F5 reads the
plugins again, as it does every plugin.

## Install

```sh
./install.sh                 # into ~/.local/share/folio/plugins
./install.sh --into <folder> # build them in <folder>, for FOLIO_PLUGINS_PATH
```

No root, nothing system-wide: Folio reads plugins from your own data folder.
It runs a plugin only while the folder and its commands belong to you and no
one else can change them (`chmod -R go-w` is in the installer for that reason).

To try a checkout without installing anything:

```sh
./install.sh --into /tmp/folio-smb-plugins
FOLIO_PLUGINS_PATH=/tmp/folio-smb-plugins folio
```

## Why there are two plugins

`FOLIO_PLUGINS_PATH` and `~/.local/share/folio/plugins` are each read for
plugin *folders*, and a folder's name is its id, so this repository holds the
commands once and the installer lays them out as two plugins:

| id | What it is | Why |
| --- | --- | --- |
| `smb` | The sidebar section, and the *Unmount Share* menu entry. | Where the mounts are kept. |
| `smb-shares` | A view (the main pane) with no section. | Folio draws a plugin's own view row *after* its section's rows, at the bottom — so a plugin that both keeps the sidebar and offers a view cannot have its Network row on top. A view with no section adds no row anywhere, so the list is reachable by the Network row (which opens `plugin:smb-shares`) and by typing that in the path bar, and nothing else about it shows. |

Both read the same state, so either one's poll can mount, list, or notice a
mount. The sidebar polls every 5 seconds (the quickest Folio allows) because a
mount made from the picker is otherwise only noticed on the next poll; the
picker polls every 20, and Folio re-polls a plugin right after its own command
finishes, so opening a computer lists its shares at once.

## What it needs

`gio` (gvfs with SMB support: `gvfs-smb`, which Omarchy ships) and `jq`.
`avahi-browse` is used for discovery when it's there; without it, computers
still come from the config file and from anything already mounted.

## Finding the computers

Three sources:

1. **mDNS.** Computers announcing `_smb._tcp` (a NAS, a Mac, Samba, and most
   Windows servers) are found with `avahi-browse` and reached by their IPv4
   address, so they connect whether or not `.local` names resolve. This is
   looked at again every minute; a look that finds nothing keeps the list it
   had, so a laptop carried off the office network keeps its shares in reach.
2. **The config file**, `~/.config/folio-smb/hosts.conf`, one computer a line:

   ```
   # Name = address, or just the address
   NAS       = nas.local
   Windows   = 192.168.0.10
   ```

   for the ones that announce nothing: Windows over WS-Discovery is the usual
   case, and a machine outside your subnet.
3. **Anything already mounted**, so a share in use is never lost: whatever
   `gio mount -l` lists, whether or not its computer is one of the above.

## Unmounting

Every mounted share is followed by **Unmount `<share>`**, with an eject icon,
which unmounts it through GVfs and says so in the status bar. Right-clicking
any file or folder inside a mounted share gives **Unmount Share** as well.

The eject being a row of its own, rather than a button at the right end of the
share's row, is Folio's plugin interface: a row can only be *opened*, and the
only control Folio draws on one itself is the ✕ that takes a row off the
sidebar (and only in "opened rows" mode, where it forgets the row rather than
running anything). A trailing button needs a change in Folio — the shape of
`#424`/`#514` in the list at the end of this file.

Known rough edge: after an unmount, a pane still showing that folder keeps
showing what it last read until you navigate somewhere else. Folio isn't told
the mount went away; the plugin only drops its rows.

## What it remembers, and where

Nothing lives in the plugin's folders. In `~/.local/state/folio-smb/`:
`hosts.json` (the computers found), `expanded.json` (the ones open in the
list), `shares/<address>.json` (the share list last read from each). Removing
that folder only means looking again. Nothing is kept between Folio's
launches, so a stale computer never shows at start.

## Checks

```sh
sh tests/check.sh
```

Reads both manifests the way Folio does, runs each poll against a state folder
of its own (your real one isn't touched), and works the row logic with made-up
computers: the sidebar holding the Network row and the mounts (and *not* a
share nobody mounted), the list holding the computers and their shares with
mounted ones drawn as drives, and what the commands say when given nothing.

## Where this is heading

Folio is getting this part itself: [#145](https://github.com/omacom/folio/pull/145)
lists a host's shares to pick from, [#424](https://github.com/omacom/folio/pull/424)
keeps the servers you connect to in a Network section,
[#514](https://github.com/omacom/folio/pull/514) adds a Network view over mDNS
with pins by address, and [#446](https://github.com/omacom/folio/pull/446)
mounts through the kernel's SMB client instead of GVfs. All four are open as of
Folio 0.8.7. If they land, this plugin's job is discovery, and it will shrink to
sitting on top of them.
