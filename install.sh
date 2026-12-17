#!/bin/sh
# Puts the plugin where Folio looks for your own. F5 in Folio, or starting it
# again, picks it up. Needs no root: it's your plugin, for your files.
#
#   ./install.sh          copy it there (safe: Folio only reads it)
#   ./install.sh --link   symlink it instead, so edits in this checkout are
#                         live -- Folio reads the plugin again on F5

set -eu
here=$(cd "$(dirname "$0")" && pwd)
source=$here/smb
target=${XDG_DATA_HOME:-$HOME/.local/share}/folio/plugins/smb

# Folio runs a plugin only when it and its commands belong to you and no one
# else can change them, not even a group.
chmod -R go-w "$source"

mkdir -p "$(dirname "$target")"
rm -rf "$target"

case ${1:-} in
    --link)
        ln -s "$source" "$target"
        echo "Linked $target -> $source"
        ;;
    --*)
        echo "Unknown option: $1" >&2
        exit 2
        ;;
    *)
        cp -a "$source" "$target"
        find "$target" -type d -exec chmod 755 {} +
        find "$target" -type f -exec chmod 644 {} +
        find "$target" -type f -name 'poll' -o -type f -name 'expand' -o -type f -name 'unmount' |
            xargs -r chmod 755
        echo "Installed to $target"
        ;;
esac

cat <<'EOF'

Press F5 in Folio, or start it again, and the SMB section appears in the
sidebar. To try a checkout without installing anything, run Folio with
FOLIO_PLUGINS_PATH pointing at this folder:

    FOLIO_PLUGINS_PATH="$(cd "$(dirname "$0")" && pwd)" folio
EOF
