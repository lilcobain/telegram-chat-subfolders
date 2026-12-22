# Chat Subfolders for Telegram iOS

![Chat Subfolders — Drag. Drop. Done.](media/Cover.png)

**Drag one chat onto another to create a folder inside the current chat list.** Drop another chat onto the folder to add it. Tap the folder to see its members, change their order or move them back into the list.

[Concept film](media/Concept.mp4) · [Simulator recording](media/Simulator.mp4) · [Integration patch](changes.patch) · [Engineering notes](IMPLEMENTATION.md) · [На русском](README.ru.md)

<img src="media/Demo.gif" width="280" alt="Animated design concept, not simulator footage">

*Concept animation · [Full quality video](media/Concept.mp4) · [Actual simulator footage](media/Simulator.mp4)*

*Design concept by Oleg Pshenichnikov. Independent prototype for Telegram iOS.*

## What you can try

1. Press and hold a **chat avatar**. Drag it onto another eligible chat and release. The two chats become one folder row.
2. Drag a third avatar onto that row. Open the folder to see all three chats.
3. In the current UI, use **… → Rename**, **Add Chats** or **Edit Chats**. In edit mode, drag the handles to reorder chats or use the minus button to return a chat to the list.
4. Choose **Ungroup Chats** to restore all members. A folder with only one remaining member dissolves automatically.

The feature groups existing conversations locally within one tab. The same chat can be organized differently in another tab. No messages move, and no server-side filter is created. Only one level of grouping is supported.

## What was tested

**On 22 December 2026**, an earlier revision ran on an **iPhone 18 Pro simulator with iOS 27.3** on an Apple Silicon MacBook Air M4 with 16 GB RAM, macOS 27.3, Xcode 27.3 (27C47) and Bazel 9.2.0. The target was `//Tests/ChatListHarness:ChatListHarness` in `debug_sim_arm64`. The app hosted Telegram’s actual `ChatListV2Screen` with six fictional conversations in a disposable local account.

| Evidence | What it establishes |
| --- | --- |
| [Simulator recording](media/Simulator.mp4) | The earlier UI creates two folders, adds Digital Nomads to the second, opens it, reorders members, removes a member and enters rename mode. The launch screen was trimmed. The recording does not show saving a new name. |
| [Concept film](media/Concept.mp4) | A 13-second animation of the intended interaction. The artwork, touch indicator, preview menus and transitions are illustrative. |
| Model checks | The Mac run reported `Chat Subfolders model checks passed`. The model and test file are unchanged from that revision. |
| Packaged revision | All three patches were applied and reversed against source exports at the pinned commit. The resulting Swift files matched the included copies. Tree-sitter parsed 22 Swift files without syntax errors. |

**Current status.** This package includes the newer UI V2 avatar preview, hover animation, folder transition and actions menu. The offline host was reconstructed from saved sources and fixes. This exact combination still needs an Xcode build and simulator run. The full Telegram app, legacy list, production account, physical devices and device-to-device sync were not validated. GitHub Actions checked the environment and source checkout only.

## Repository map

| Path | Contents |
| --- | --- |
| [BASE_COMMIT](BASE_COMMIT) | [Telegram iOS 13.5 source revision](https://github.com/TelegramMessenger/Telegram-iOS/commit/4334a025cfdfcbf10ed5d98d5f07914797e7c19f) |
| [changes.patch](changes.patch) | Feature and model tests across 14 Swift files. No harness, signing, Bazel or Xcode project edits. |
| [source/](source/) · [files.txt](files.txt) | Full post-patch copies and their paths relative to Telegram-iOS. Use these for code review. |
| [support/postbox-imports.patch](support/postbox-imports.patch) | Two explicit Postbox importer exceptions needed by this revision’s Make.py checks. Review separately before upstream integration. |
| [support/harness.patch](support/harness.patch) | Optional test target, Postbox test visibility and harness-only preview guards. Apply after the feature. |
| [tests/ChatListHarness/](tests/ChatListHarness/) | Readable copy of the test target, including the scene delegate, layout host and account stubs. |
| [verify.sh](verify.sh) · [tests/run.sh](tests/run.sh) | Isolated patch checks and a local Apple Silicon simulator launcher. |
| [IMPLEMENTATION.md](IMPLEMENTATION.md) | Source map, persistence, gesture validation, known limitations and test checklist. |
| [media/](media/) | Design film, preview image and simulator recording. |

## Check or apply

Use a **separate clean checkout** at the revision recorded in `BASE_COMMIT`. The example assumes the extracted package and Telegram-iOS are sibling directories. If your local checkout already has an earlier patch, use the isolated check first. Do not apply the patch over your working copy or copy the source snapshots on top of it.

```bash
cd Telegram-iOS
PKG="$(cd ../Chat-Subfolders && pwd)"
bash "$PKG/verify.sh"
```

The script reads the pinned Git commit into a temporary directory. It checks patch order, compares files and reverses the patches there. On macOS it also parses the Swift sources and runs the model checks. It does not compile Telegram or modify the current checkout.

To integrate into a clean copy, run this block in the same shell. The second patch is required by the import checker while the two new files directly import Postbox.

```bash
(
  set -e
  test "$(git rev-parse HEAD)" = "$(cat "$PKG/BASE_COMMIT")"
  test -z "$(git status --porcelain)"
  git apply --check "$PKG/changes.patch" "$PKG/support/postbox-imports.patch"
  git apply "$PKG/changes.patch" "$PKG/support/postbox-imports.patch"
)
```

### Optional simulator test

After integration, apply the test overlay in the same checkout. Follow [Telegram’s setup guide](https://github.com/TelegramMessenger/Telegram-iOS/blob/4334a025cfdfcbf10ed5d98d5f07914797e7c19f/README.md) to initialize the local configuration and Bazel binary. The pinned version requests Xcode 27.1. The recorded build used the project’s Xcode version override with 27.3. Keep your configuration and credentials local.

```bash
git apply --check "$PKG/support/harness.patch" && git apply "$PKG/support/harness.patch"
```

On a configured Apple Silicon Mac with the simulator installed, run the following from Telegram-iOS. The launcher uses a cache under your home directory by default. Set `BUILD_CACHE` to another directory if needed. A simulator UDID also works as the argument.

```bash
bash "$PKG/tests/run.sh" "iPhone 18 Pro"
```

The launcher requests two Bazel jobs and two Swift compiler jobs. The recorded build used two Bazel jobs and Swift `-j 8`. Changing Swift flags can cause cache misses. The launcher requires an initialized checkout and does not create signing profiles or modify project settings.

To remove the changes, reverse only patches you installed, starting with the optional harness, then the importer exceptions, then the feature. Use `git apply --check -R` before each `git apply -R`. Preserve any later edits separately.

## Credentials and privacy

No personal API credentials, signing certificates or local build configuration are distributed. The offline harness uses synthetic values (`apiId: 1`, `apiHash: "composer-harness"`), not real credentials. A developer preparing the upstream build must supply their own local configuration as required by Telegram.

## Scope and attribution

Telegram source files and the ComposerHarness-derived test code retain their upstream licensing. See the [upstream repository](https://github.com/TelegramMessenger/Telegram-iOS/tree/4334a025cfdfcbf10ed5d98d5f07914797e7c19f). This package contains the changed files and test host. The complete Telegram dependency tree must come from the upstream repository.
