#!/bin/sh
# Checks the plugin against the interface Folio reads, without touching the
# network or the real Folio: the manifest, the commands' shape, the row logic
# with made-up computers, and what the commands say when they're given nothing.

set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
plugin=$here/smb
failures=0

ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; failures=$((failures + 1)); }

check() {
    if [ "$2" = ok ]; then ok "$1"; else bad "$1"; fi
}

# The manifest: the interface version, programs that exist, a section that has
# a title, actions with the keys Folio insists on.
jq -e '.folio == 1' "$plugin/manifest.json" >/dev/null 2>&1 &&
    check "manifest is written for interface version 1" ok || check "manifest is written for interface version 1" no
jq -e '.section.title | length > 0' "$plugin/manifest.json" >/dev/null 2>&1 &&
    check "the section has a title" ok || check "the section has a title" no
missing=""
for program in $(jq -r '.requires[]?' "$plugin/manifest.json"); do
    command -v "$program" >/dev/null 2>&1 || missing="$missing $program"
done
[ -z "$missing" ] && check "every required program is on PATH" ok || check "every required program is on PATH ($missing)" no
for command in $(jq -r '.poll.command[], .actions[].command[]' "$plugin/manifest.json"); do
    case $command in
        ./*)
            file=$plugin/${command#./}
            [ -x "$file" ] && check "$command is there and executable" ok || check "$command is there and executable" no
            [ -n "$(find "$file" -perm /022 -print -quit 2>/dev/null)" ] &&
                check "$command isn't writable by others" no || check "$command isn't writable by others" ok
            ;;
    esac
done

# A poll that answers in the shape Folio reads, from a state folder of its own
# so the real one isn't touched.
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
poll_out=$(cd "$plugin" && XDG_STATE_HOME=$scratch XDG_CONFIG_HOME=$scratch FOLIO_LANGUAGE=en ./poll)
printf '%s' "$poll_out" | jq -e '.items | type == "array"' >/dev/null 2>&1 &&
    check "the poll prints one JSON object with items" ok || check "the poll prints one JSON object with items" no
printf '%s' "$poll_out" |
    jq -e 'all(.items[]; (.id | length > 0) and (.name | length > 0))' >/dev/null 2>&1 &&
    check "every item has an id and a name" ok || check "every item has an id and a name" no
printf '%s' "$poll_out" |
    jq -e '[.items[].id] | length == (unique | length)' >/dev/null 2>&1 &&
    check "no two items share an id" ok || check "no two items share an id" no
printf '%s' "$poll_out" |
    jq -e 'all(.items[] | select(.open) | .open; has("path") or has("mount") or has("run"))' >/dev/null 2>&1 &&
    check "every open is a path, a mount or a run" ok || check "every open is a path, a mount or a run" no

# The rows themselves, from made-up state: a computer whose shares are listed
# and one of them mounted, and a mount nobody announced.
rows=$(jq -n -f "$plugin/items.jq" \
    --argjson hosts '[{"name":"nas","hostname":"nas.local","address":"10.0.0.2"}]' \
    --argjson expanded '["10.0.0.2"]' \
    --argjson shares '{"10.0.0.2":["media","backup"]}' \
    --argjson mounted '[{"server":"10.0.0.2","share":"media","uri":"smb://10.0.0.2/media/"},{"server":"other.local","share":"docs","uri":"smb://other.local/docs/"}]')
[ "$(printf '%s' "$rows" | jq -r '[.items[].id] | join(" ")')" = \
  "host:10.0.0.2 smb://10.0.0.2/media unmount:10.0.0.2/media smb://10.0.0.2/backup smb://other.local/docs unmount:other.local/docs" ] &&
    check "the rows are the computer, its shares, the mounts, each with an unmount" ok ||
    check "the rows are the computer, its shares, the mounts, each with an unmount" no
[ "$(printf '%s' "$rows" | jq -r '.items[] | select(.id == "smb://10.0.0.2/media") | .icon')" = drive ] &&
    check "a mounted share is drawn as a drive" ok || check "a mounted share is drawn as a drive" no
[ "$(printf '%s' "$rows" | jq -r '.items[] | select(.id == "smb://10.0.0.2/backup") | .icon')" = folder ] &&
    check "an unmounted share is drawn as a folder" ok || check "an unmounted share is drawn as a folder" no
[ "$(printf '%s' "$rows" | jq -r '.items[] | select(.id == "unmount:10.0.0.2/media") | .open.run[0]')" = ./unmount ] &&
    check "the unmount row runs the unmount command" ok || check "the unmount row runs the unmount command" no
[ "$(printf '%s' "$rows" | jq -r '.items[] | select(.id == "host:10.0.0.2") | .open.run[0]')" = ./expand ] &&
    check "the computer row runs the expand command" ok || check "the computer row runs the expand command" no

# Nothing to work with is an answer, not a crash.
echo_arg() { (cd "$plugin" && XDG_STATE_HOME=$scratch XDG_CONFIG_HOME=$scratch "$1") | jq -e 'has("error")' >/dev/null 2>&1; }
echo_arg ./expand && check "expand without a computer says so" ok || check "expand without a computer says so" no
echo_arg ./unmount && check "unmount without anything to unmount says so" ok || check "unmount without anything to unmount says so" no

[ "$failures" = 0 ] && echo "all checks passed" || echo "$failures check(s) failed"
exit "$failures"
