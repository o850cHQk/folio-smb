# Shared bits for the plugin's commands. Folio runs every command in the
# plugin's folder, so each one sources this as ./lib.sh.

# Where what the plugin remembers goes: the computers it has found, the
# shares it has listed, and the computers opened in the sidebar.
state_dir() {
    printf '%s/folio-smb' "${XDG_STATE_HOME:-$HOME/.local/state}"
}

# Computers given by hand, for the ones that don't announce themselves.
config_dir() {
    printf '%s/folio-smb' "${XDG_CONFIG_HOME:-$HOME/.config}"
}

# Where GVfs keeps what is mounted.
gvfs_root() {
    printf '/run/user/%s/gvfs' "$(id -u)"
}

# Whether a file is missing or older than the seconds given.
stale() {
    file=$1
    seconds=$2
    [ -r "$file" ] || { echo yes; return; }
    age=$(( $(date +%s) - $(stat -c %Y "$file" 2>/dev/null || echo 0) ))
    if [ "$age" -gt "$seconds" ]; then echo yes; else echo no; fi
}

# Undoes GVfs's percent-coding, which it puts in mount names (a%b%20c, a%20b).
decode() {
    printf '%b' "$(printf '%s' "$1" | sed 's/%/\\x/g')"
}

# The SMB shares mounted now, as server<TAB>share<TAB>address, one per line.
mount_pairs() {
    gio mount -l 2>/dev/null | grep -o 'smb://[^ ]*' | while IFS= read -r uri; do
        rest=${uri#smb://}
        rest=${rest%/}
        server=$(decode "${rest%%/*}")
        share=$(decode "${rest#*/}")
        [ -n "$server" ] && [ -n "$share" ] || continue
        printf '%s\t%s\t%s\n' "$server" "$share" "smb://$server/$share/"
    done
}

# The mounted shares as the array of objects the jq programs read.
mounted_json() {
    mount_pairs | jq -Rsc '
        split("\n") | map(select(length > 0) | split("\t"))
        | map({server: .[0], share: .[1], uri: .[2]})
    '
}

# Turns the share a GVfs folder is for into its address, `smb://host/share/`.
url_from_gvfs() {
    rest=${1#"$(gvfs_root)"}
    rest=${rest#/}
    name=${rest%%/*}
    case $name in
        smb-share:*) ;;
        *) return 0 ;;
    esac
    name=${name#smb-share:}
    server=$(decode "$(printf '%s' "$name" | sed -n 's/.*server=\([^,]*\).*/\1/p')")
    share=$(decode "$(printf '%s' "$name" | sed -n 's/.*share=\([^,]*\).*/\1/p')")
    [ -n "$server" ] && [ -n "$share" ] || return 0
    printf 'smb://%s/%s/' "$server" "$share"
}

# Computers announcing SMB over mDNS: name<TAB>hostname<TAB>address.
avahi_hosts() {
    command -v avahi-browse >/dev/null 2>&1 || return 0
    timeout 5 avahi-browse -rtp --terminate _smb._tcp 2>/dev/null |
        awk -F';' '$1 == "=" && $3 == "IPv4" && $8 != "" { print $4 "\t" $7 "\t" $8 }'
}

# Computers named in the config file, one `Name = address` or `address` a line.
manual_hosts() {
    file="$(config_dir)/hosts.conf"
    [ -r "$file" ] || return 0
    sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$file" | while IFS= read -r line; do
        case $line in
            *=*)
                name=$(printf '%s' "${line%%=*}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                address=${line#*=}
                ;;
            *) name= address=$line ;;
        esac
        address=$(printf '%s' "$address" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s#^smb://##; s#/$##')
        [ -n "$address" ] || continue
        [ -n "$name" ] || name=$address
        printf '%s\t%s\t%s\n' "$name" "$address" "$address"
    done
}

# Whether the Folio running here draws a trailing button on a plugin's row:
# the locally patched build installs a marker file a stock one doesn't have.
# Without it, the sidebar unmount falls back to a row of its own.
folio_row_buttons() {
    [ -r /usr/share/folio/row-buttons ] && echo yes || echo no
}

# Looks for the computers on the network and writes them where the poll
# reads them; a look that finds nothing leaves the ones known already.
write_hosts() {
    file=$1
    found=$(
        {
            avahi_hosts
            manual_hosts
            # A share mounted from somewhere nobody announced is still a computer.
            mount_pairs | awk -F'\t' '{ print $1 "\t" $1 "\t" $1 }'
        } | jq -Rsc '
            split("\n") | map(select(length > 0) | split("\t"))
            | map({name: .[0], hostname: (.[1] // ""), address: (.[2] // "")})
            | map(select(.name != "" and .address != ""))
            | unique_by(.address | ascii_downcase)
            | sort_by(.name | ascii_downcase)
        '
    )
    case $found in
        ''|'[]') return 0 ;;
    esac
    printf '%s\n' "$found" > "$file.new" && mv "$file.new" "$file"
}
