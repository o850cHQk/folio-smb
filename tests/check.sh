#!/bin/sh
# Checks both halves of the plugin against the interface Folio reads, without
# touching the network or the real Folio: the manifests, the commands' shape,
# the row logic with made-up computers, and what the commands say when they're
# given nothing.

set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
shared=$here/shared
failures=0

ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; failures=$((failures + 1)); }

check() {
    if [ "$2" = ok ]; then ok "$1"; else bad "$1"; fi
}

# The manifests: the interface version, programs that exist, a section that has
# a title, a view with a title, and commands that are there and trusted.
for id in smb smb-shares; do
    manifest=$here/manifests/$id.json
    jq -e '.folio == 1' "$manifest" >/dev/null 2>&1 &&
        check "$id: written for interface version 1" ok || check "$id: written for interface version 1" no
    missing=""
    for program in $(jq -r '.requires[]?' "$manifest"); do
        command -v "$program" >/dev/null 2>&1 || missing="$missing $program"
    done
    [ -z "$missing" ] && check "$id: every required program is on PATH" ok ||
        check "$id: every required program is on PATH ($missing)" no
    for command in $(jq -r '.poll.command[], .actions[]?.command[]?' "$manifest"); do
        case $command in
            ./*)
                file=$shared/${command#./}
                [ -x "$file" ] && check "$id: $command is there and executable" ok ||
                    check "$id: $command is there and executable" no
                [ -n "$(find "$file" -perm /022 -print -quit 2>/dev/null)" ] &&
                    check "$id: $command isn't writable by others" no ||
                    check "$id: $command isn't writable by others" ok
                ;;
        esac
    done
done

jq -e '.section.title | length > 0' "$here/manifests/smb.json" >/dev/null 2>&1 &&
    check "the sidebar plugin has a titled section" ok || check "the sidebar plugin has a titled section" no
jq -e '.view.title | length > 0' "$here/manifests/smb-shares.json" >/dev/null 2>&1 &&
    check "the view plugin has a titled view" ok || check "the view plugin has a titled view" no
jq -e 'has("section") | not' "$here/manifests/smb-shares.json" >/dev/null 2>&1 &&
    check "the view plugin has no section, so it adds no sidebar row" ok ||
    check "the view plugin has no section, so it adds no sidebar row" no
jq -e '.actions | length == 1' "$here/manifests/smb.json" >/dev/null 2>&1 &&
    check "only one plugin offers Unmount Share, so the menu shows it once" ok ||
    check "only one plugin offers Unmount Share, so the menu shows it once" no

# A poll that answers in the shape Folio reads, from a state folder of its own
# so the real one isn't touched.
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
for mode in sidebar shares; do
    poll_out=$(cd "$shared" && XDG_STATE_HOME=$scratch XDG_CONFIG_HOME=$scratch FOLIO_LANGUAGE=en ./poll "$mode")
    printf '%s' "$poll_out" | jq -e '.items | type == "array"' >/dev/null 2>&1 &&
        check "the $mode poll prints one JSON object with items" ok ||
        check "the $mode poll prints one JSON object with items" no
    printf '%s' "$poll_out" |
        jq -e 'all(.items[]; (.id | length > 0) and (.name | length > 0))' >/dev/null 2>&1 &&
        check "the $mode poll gives every item an id and a name" ok ||
        check "the $mode poll gives every item an id and a name" no
    printf '%s' "$poll_out" |
        jq -e '[.items[].id] | length == (unique | length)' >/dev/null 2>&1 &&
        check "the $mode poll gives no two items the same id" ok ||
        check "the $mode poll gives no two items the same id" no
    printf '%s' "$poll_out" |
        jq -e 'all(.items[] | select(.open) | .open; has("path") or has("mount") or has("run"))' >/dev/null 2>&1 &&
        check "the $mode poll: every open is a path, a mount or a run" ok ||
        check "the $mode poll: every open is a path, a mount or a run" no
done

hosts='[{"name":"nas","hostname":"nas.local","address":"10.0.0.2"}]'
expanded='["10.0.0.2"]'
shares='{"10.0.0.2":["media","backup"]}'
mounted='[{"server":"10.0.0.2","share":"media","uri":"smb://10.0.0.2/media/"},{"server":"other.local","share":"docs","uri":"smb://other.local/docs/"}]'

# The sidebar: the Network row first, then what's mounted -- no folder that
# nobody has mounted. Two shapes: on its own row (stock Folio), or as the
# button at the mount row's end (the locally patched one).
sidebar=$(jq -n -f "$shared/items-sidebar.jq" --argjson mounted "$mounted" --argjson inline false)
[ "$(printf '%s' "$sidebar" | jq -r '[.items[].id] | join(" ")')" = \
  "network smb://10.0.0.2/media unmount:10.0.0.2/media smb://other.local/docs unmount:other.local/docs" ] &&
    check "the sidebar is the Network row and the mounts, each with its unmount" ok ||
    check "the sidebar is the Network row and the mounts, each with its unmount" no
patched=$(jq -n -f "$shared/items-sidebar.jq" --argjson mounted "$mounted" --argjson inline true)
[ "$(printf '%s' "$patched" | jq -r '[.items[].id] | join(" ")')" = \
  "network smb://10.0.0.2/media smb://other.local/docs" ] &&
    check "with the patched Folio there's no unmount row, just the mount" ok ||
    check "with the patched Folio there's no unmount row, just the mount" no
[ "$(printf '%s' "$patched" | jq -r '.items[] | select(.id == "smb://10.0.0.2/media") | .button.command | join(" ")')" = \
  "./unmount smb://10.0.0.2/media/" ] &&
    check "the mount's row button runs the unmount command" ok ||
    check "the mount's row button runs the unmount command" no
[ "$(printf '%s' "$patched" | jq -r '.items[] | select(.id == "smb://10.0.0.2/media") | .button.glyph')" = eject ] &&
    check "the mount's row button is the eject glyph" ok ||
    check "the mount's row button is the eject glyph" no
[ "$(printf '%s' "$patched" | jq -r '.items[] | select(.id == "smb://10.0.0.2/media") | .button.text')" = "Unmount %1" ] &&
    check "the row button is labelled with the plugin's template" ok ||
    check "the row button is labelled with the plugin's template" no
[ "$(printf '%s' "$patched" | jq -r '.items[] | select(.id == "network") | .button')" = null ] &&
    check "the Network row has no button" ok || check "the Network row has no button" no
[ "$(printf '%s' "$sidebar" | jq -r '.items[0].name')" = Network ] &&
    check "the Network row is first, above the mounts" ok ||
    check "the Network row is first, above the mounts" no
[ "$(printf '%s' "$sidebar" | jq -r '.items[0].open.path')" = plugin:smb-shares ] &&
    check "the Network row opens the list of computers" ok ||
    check "the Network row opens the list of computers" no
[ "$(printf '%s' "$sidebar" | jq -r '.items[].id' | grep -c 'backup' || true)" = 0 ] &&
    check "a share nobody has mounted isn't in the sidebar" ok ||
    check "a share nobody has mounted isn't in the sidebar" no
[ "$(printf '%s' "$sidebar" | jq -r '.items[] | select(.id == "unmount:10.0.0.2/media") | .open.run[0]')" = ./unmount ] &&
    check "the unmount row runs the unmount command" ok ||
    check "the unmount row runs the unmount command" no

# The view: the computers, the shares of the one opened, the mounts, and no
# unmount rows (the sidebar owns those).
view=$(jq -n -f "$shared/items-shares.jq" \
    --argjson hosts "$hosts" --argjson expanded "$expanded" \
    --argjson shares "$shares" --argjson mounted "$mounted")
[ "$(printf '%s' "$view" | jq -r '[.items[].id] | join(" ")')" = \
  "host:10.0.0.2 smb://10.0.0.2/media smb://10.0.0.2/backup smb://other.local/docs" ] &&
    check "the view lists the computer, its shares and the odd mount" ok ||
    check "the view lists the computer, its shares and the odd mount" no
[ "$(printf '%s' "$view" | jq -r '.items[] | select(.id == "smb://10.0.0.2/media") | .icon')" = drive ] &&
    check "a mounted share is drawn as a drive" ok || check "a mounted share is drawn as a drive" no
[ "$(printf '%s' "$view" | jq -r '.items[] | select(.id == "smb://10.0.0.2/backup") | .icon')" = folder ] &&
    check "an unmounted share is drawn as a folder" ok ||
    check "an unmounted share is drawn as a folder" no
[ "$(printf '%s' "$view" | jq -r '.items[] | select(.id == "smb://10.0.0.2/backup") | .open.mount')" = "smb://10.0.0.2/backup/" ] &&
    check "an unmounted share mounts when it's opened" ok ||
    check "an unmounted share mounts when it's opened" no
[ "$(printf '%s' "$view" | jq -r '.items[] | select(.id == "host:10.0.0.2") | .open.run[0]')" = ./expand ] &&
    check "the computer row runs the expand command" ok ||
    check "the computer row runs the expand command" no

# A second computer, unopened, adds no shares.
view2=$(jq -n -f "$shared/items-shares.jq" \
    --argjson hosts '[{"name":"nas","hostname":"nas.local","address":"10.0.0.2"},{"name":"box","hostname":"","address":"10.0.0.9"}]' \
    --argjson expanded '["10.0.0.2"]' --argjson shares "$shares" --argjson mounted '[]')
[ "$(printf '%s' "$view2" | jq -r '[.items[] | select(.id | startswith("host:")) | .name] | join(" ")')" = "box nas" ] &&
    check "an unopened computer lists no shares" ok ||
    check "an unopened computer lists no shares" no

# Nothing to work with is an answer, not a crash.
echo_arg() { (cd "$shared" && XDG_STATE_HOME=$scratch XDG_CONFIG_HOME=$scratch "$1") | jq -e 'has("error")' >/dev/null 2>&1; }
echo_arg ./expand && check "expand without a computer says so" ok || check "expand without a computer says so" no
echo_arg ./unmount && check "unmount without anything to unmount says so" ok ||
    check "unmount without anything to unmount says so" no
(cd "$shared" && XDG_STATE_HOME=$scratch ./poll nonsense >/dev/null 2>&1) &&
    check "the poll refuses a mode it doesn't know" no ||
    check "the poll refuses a mode it doesn't know" ok

[ "$failures" = 0 ] && echo "all checks passed" || echo "$failures check(s) failed"
exit "$failures"
