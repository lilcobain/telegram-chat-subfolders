#!/bin/bash
# Run from the Telegram-iOS root. No changes to the current checkout.
set -euo pipefail
pkg="$(cd "$(dirname "$0")" && pwd)"
base="$(cat "$pkg/BASE_COMMIT")"
test "$(git rev-parse --show-toplevel)" = "$PWD" || { echo "Run from the Telegram-iOS root."; exit 1; }
git cat-file -e "$base^{commit}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
paths=()
while IFS= read -r f; do
    if git cat-file -e "$base:$f" 2>/dev/null; then paths+=("$f"); fi
done < "$pkg/files.txt"
git archive "$base" "${paths[@]}" submodules/Postbox/AllowedImporters.txt submodules/Postbox/BUILD | tar -xf - -C "$tmp"
cd "$tmp"
git init -q
git add .
patches=("$pkg/changes.patch" "$pkg/support/postbox-imports.patch" "$pkg/support/harness.patch")
for patch in "${patches[@]}"; do
    git apply --check --whitespace=error-all "$patch"
    git apply --whitespace=error-all "$patch"
    if [[ "$patch" = "$pkg/changes.patch" ]]; then
        while IFS= read -r f; do cmp "$pkg/source/$f" "$f"; done < "$pkg/files.txt"
    fi
done
diff -r "$pkg/tests/ChatListHarness" Tests/ChatListHarness
echo "Patch application and source comparison passed."
if command -v xcrun >/dev/null; then
    files=()
    while IFS= read -r f; do files+=("$pkg/source/$f"); done < "$pkg/files.txt"
    xcrun swiftc -frontend -parse "${files[@]}"
    xcrun swiftc -frontend -parse Tests/ChatListHarness/{AppContext,Sources}/*.swift submodules/ChatListUI/Sources/Node/ChatListItem.swift
    xcrun --sdk macosx swiftc -parse-as-library -D SUBFOLDER_MODEL_CHECK submodules/ChatListUI/Sources/ChatSubfolderState.swift submodules/ChatListUI/Tests/ChatSubfolderTests.swift -o "$tmp/check"
    "$tmp/check"
else
    echo 'SKIP Swift parse and model tests (xcrun unavailable).'
fi
for i in 2 1 0; do git apply -R "${patches[$i]}"; done
git diff --exit-code --quiet
test -z "$(git ls-files --others)"
echo "Reverse application passed."
