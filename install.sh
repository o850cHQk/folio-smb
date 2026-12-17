#!/bin/sh
# Puts the two halves of the plugin where Folio looks for your own. F5 in
# Folio, or starting it again, picks them up. Needs no root: it's your plugin,
# for your files.
#
#   ./install.sh                 install into ~/.local/share/folio/plugins
#   ./install.sh --into <folder> build them into <folder> instead, which is
#                                what FOLIO_PLUGINS_PATH wants for trying a
#                                checkout without installing anything

set -eu
here=$(cd "$(dirname "$0")" && pwd)

# Folio runs a plugin only when it and its commands belong to you and no one
# else can change them, not even a group. (Bare symlinks into this checkout
# are refused for that reason, so --into copies rather than links.)
chmod -R go-w "$here/shared" "$here/manifests"

compose() {
    dest=$1
    mkdir -p "$dest"
    for id in smb smb-shares; do
        rm -rf "$dest/$id"
        cp -a "$here/shared" "$dest/$id"
        cp -a "$here/manifests/$id.json" "$dest/$id/manifest.json"
        find "$dest/$id" -type d -exec chmod 755 {} +
        find "$dest/$id" -type f ! -name poll ! -name expand ! -name unmount -exec chmod 644 {} +
        for command in poll expand unmount; do
            chmod 755 "$dest/$id/$command"
        done
        echo "Wrote $dest/$id"
    done
}

case ${1:-} in
    --into)
        compose "${2:?--into wants a folder}"
        cat <<EOF

Try it with Folio reading them in place:

    FOLIO_PLUGINS_PATH="$2" folio
EOF
        ;;
    --*)
        echo "Unknown option: $1" >&2
        echo "Usage: install.sh [--into <folder>]" >&2
        exit 2
        ;;
    *)
        compose "${XDG_DATA_HOME:-$HOME/.local/share}/folio/plugins"
        cat <<'EOF'

Press F5 in Folio, or start it again, and the SMB section appears in the
sidebar: a Network row that opens the list of computers, then the shares
mounted now, each with the row that unmounts it.
EOF
        ;;
esac
