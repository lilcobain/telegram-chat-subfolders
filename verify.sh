#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo="${TELEGRAM_REPO:-/Volumes/AdobeSSD/Development/Telegram-iOS}"
mode="${1:---check}"
case "$mode" in --apply|--check|--restore-v1|--undo) ;; *) echo "Use --check, --apply, --restore-v1 or --undo."; exit 2;; esac
cd "$repo"
test "$(git rev-parse HEAD)" = "$(cat "$here/BASE_COMMIT")" || { echo "Different base revision. No changes."; exit 1; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/subfolders.XXXXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT
files=()
while IFS= read -r f; do
    case "$f" in
        *..*|/*) exit 1;;
        submodules/ChatListUI/Sources/*.swift|submodules/ChatListUI/Tests/*.swift|submodules/TelegramUI/Components/ChatList/ChatListV2Screen/Sources/*.swift) files+=("$f");;
        *) echo "Unexpected path: $f"; exit 1;;
    esac
done < "$here/files.txt"
test "${#files[@]}" -eq 14
full="$here/changes.patch"
upgrade="$here/upgrade.patch"
git apply --numstat "$full" | cut -f3 > "$tmp/paths"
cmp "$here/files.txt" "$tmp/paths"
git apply --numstat "$upgrade" | cut -f3 > "$tmp/paths"
while IFS= read -r f; do grep -Fxq "$f" "$here/files.txt" || exit 1; done < "$tmp/paths"
# Build three exact reference trees. No temporary indexes in the user's repository.
for state in base v1 v2; do mkdir "$tmp/$state"; done
git archive HEAD submodules/ChatListUI submodules/TelegramUI/Components/ChatList/ChatListV2Screen | tar -xf - -C "$tmp/base"
cp -R "$tmp/base/." "$tmp/v2/"
(cd "$tmp/v2" && git apply --whitespace=error-all "$full")
cp -R "$tmp/v2/." "$tmp/v1/"
(cd "$tmp/v1" && git apply --reverse --whitespace=error-all "$upgrade")
matches() {
    local f
    for f in "${files[@]}"; do
        if [ -L "$f" ]; then return 1; fi
        if [ -f "$tmp/$1/$f" ]; then
            cmp -s "$tmp/$1/$f" "$f" || return 1
        elif [ -e "$f" ]; then return 1
        fi
    done
}
if matches v2; then state=v2
elif matches v1; then state=v1
elif matches base; then state=base
else echo 'Files differ from the base and both known patches. Nothing overwritten.' >&2; exit 1
fi
echo "Detected: $state"
if [ "$mode" = --undo ] || [ "$mode" = --restore-v1 ]; then
    [ "$state" = v2 ] || { echo "Expected v2. No changes."; exit 1; }
    patch="$full"; target=base
    if [ "$mode" = --restore-v1 ]; then patch="$upgrade"; target=v1; fi
    git apply --check --reverse "$patch"
    git apply --reverse "$patch"
    matches "$target"
    echo "Restored $target."
    exit 0
fi
if ! command -v xcrun >/dev/null; then echo 'Xcode tools required. No changes.' >&2; exit 3; fi
(
    cd "$tmp/v2"
    xcrun swiftc -frontend -parse "${files[@]}"
    echo 'Swift parse passed (14 files).'
    xcrun --sdk macosx swiftc -parse-as-library -D SUBFOLDER_MODEL_CHECK \
        submodules/ChatListUI/Sources/ChatSubfolderState.swift \
        submodules/ChatListUI/Tests/ChatSubfolderTests.swift -o "$tmp/test"
    "$tmp/test"
)
if [ "$mode" = --check ]; then echo 'Check only. No changes.'; exit 0; fi
if [ "$state" = v2 ]; then echo 'Already installed. No changes.'; exit 0; fi
patch="$full"
if [ "$state" = v1 ]; then patch="$upgrade"; fi
matches "$state" || { echo "Concurrent edits detected. No changes."; exit 1; }
git apply --check --whitespace=error-all "$patch"
git apply --whitespace=error-all "$patch"
matches v2
echo 'Chat Subfolders v2 installed. UI still needs a Telegram simulator build.'
