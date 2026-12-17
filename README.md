# folio-smb: SMB shares in Folio

A plugin for [Folio](https://github.com/omacom/folio), Omarchy's file manager,
that puts the computers sharing files on your network in the sidebar, lists a
computer's shares when you open it, mounts a share through GVfs when you pick
it, and gives every mounted share a row that unmounts it.

```
SMB
  R00122            <- a computer found on the network
  data         ⏏  Unmount data     <- mounted shares, each with its eject row
  home
  homes
  tech
  Network  5       <- the view: everything in the main pane
```

Opening a computer asks it what it shares (the same list Nautilus showed), so
you pick a share by name instead of typing `smb://host/share/` into the path
bar. Opening a share mounts it and goes in. F5 reads the plugin again, as it
does every plugin.

## Install

```sh
./install.sh          # copy it to ~/.local/share/folio/plugins/smb
./install.sh --link   # symlink instead, so edits here are live
```

No root, nothing system-wide: Folio reads plugins from your own data folder.
It runs the plugin only while the folder and its commands belong to you and no
one else can change them (`chmod -R go-w` is in the installer for that reason).

To try it without installing anything:

```sh
FOLIO_PLUGINS_PATH=$PWD folio
```

## What it needs

`gio` (gvfs with SMB support: `gvfs-smb`, which Omarchy ships) and `jq`.
`avahi-browse` is used for discovery when it's there; without it, computers
still come from the config file and from anything already mounted.

## Finding the computers

Three sources, in this order:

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
   `gio mount -l` lists that isn't one of the above shows as its own row at the
   end of the section, with its Unmount row.

## Unmounting

Folio's plugin interface has no button of its own on a sidebar row, so the
eject is a row: every mounted share is followed by **Unmount `<share>`**, with
an eject icon, which unmounts it through GVfs and says so in the status bar.
An unmounted share has no such row.

Two more ways, both Folio's own menus:

- Right-click any file or folder inside a mounted share → **Unmount Share**.
- The same when the share is stale: the row is there whether or not the
  computer still announces itself.

Known rough edge: after an unmount, a pane still showing that folder keeps
showing what it last read until you navigate somewhere else. Folio isn't told
the mount went away; the plugin only removes its rows.

## What it remembers, and where

Nothing lives in the plugin's folder. In
`~/.local/state/folio-smb/`: `hosts.json` (the computers found), `expanded.json`
(the ones open in the sidebar), `shares/<address>.json` (the share list last
read from each). Removing that folder only means looking again. Nothing is
kept between Folio's launches, so a stale computer never shows at start.

Whether a sidebar row is shown while you're inside it — the lit row — Folio
works out itself from the mount, not from us.

## Checks

```sh
sh tests/check.sh
```

Reads the manifest the way Folio does, runs the poll against a state folder of
its own (your real one isn't touched), and works the row logic with made-up
computers: a mounted share drawn as a drive with its unmount row, an unmounted
one as a folder, a mount nobody announced still reachable.

## Where this is heading

Folio is getting this part itself: [#145](https://github.com/omacom/folio/pull/145)
lists a host's shares to pick from, [#424](https://github.com/omacom/folio/pull/424)
keeps the servers you connect to in a Network section,
[#514](https://github.com/omacom/folio/pull/514) adds a Network view over mDNS
with pins by address, and [#446](https://github.com/omacom/folio/pull/446)
mounts through the kernel's SMB client instead of GVfs. All four are open as of
Folio 0.8.7. If they land, this plugin's job is discovery, and it will shrink to
sitting on top of them.
