# Engineering notes

[Overview](README.md) · [Setup](#check-or-apply) · [Testing](#what-was-tested) · [File manifest](files.txt)

## From a gesture to a folder

The original ChatFolderDrag experiment targeted existing filters. This implementation creates a local group in the active list. It preserves Telegram’s choice of list backend.

| File in the review snapshot | Responsibility |
| --- | --- |
| [ChatFolderDragCoordinator.swift](source/submodules/ChatListUI/Sources/ChatFolderDragCoordinator.swift) | Binds UIKit drag and drop to the list, checks the local payload, resolves targets and commits state. |
| [ChatSubfolderState.swift](source/submodules/ChatListUI/Sources/ChatSubfolderState.swift) | Value model, membership rules, operations, validity checks and row placement. |
| [ChatSubfolderItem.swift](source/submodules/ChatListUI/Sources/ChatSubfolderItem.swift) | Converts eligible entries to members and renders a stable folder row with Telegram avatars and unread counts. |
| [ChatSubfolderPanel.swift](source/submodules/ChatListUI/Sources/ChatSubfolderPanel.swift) | UIKit panel, actions, rename field, picker, reorder handles and member removal. |
| [ChatContextMenus.swift](source/submodules/ChatListUI/Sources/ChatContextMenus.swift) | Rechecks peers outside the loaded window using TelegramEngine before navigation. |
| [ChatListItem.swift](source/submodules/ChatListUI/Sources/Node/ChatListItem.swift) | Reserves eligible avatar presses for dragging. Other long presses keep Telegram’s context behavior in the feature patch. |
| [ChatListNodeEntries.swift](source/submodules/ChatListUI/Sources/Node/ChatListNodeEntries.swift) | Folder identity and entry conversion. |
| [ChatListNode.swift](source/submodules/ChatListUI/Sources/Node/ChatListNode.swift), [ChatListContainerItemNode.swift](source/submodules/ChatListUI/Sources/ChatListContainerItemNode.swift), [ChatListController.swift](source/submodules/ChatListUI/Sources/ChatListController.swift) | Shared node state and legacy list integration. |
| [ChatListV2ScreenComponent.swift](source/submodules/TelegramUI/Components/ChatList/ChatListV2Screen/Sources/ChatListV2ScreenComponent.swift) | Limits interaction to the active root page and checks search, pager and inline states. |
| [ChatListV2PageView.swift](source/submodules/TelegramUI/Components/ChatList/ChatListV2Screen/Sources/ChatListV2PageView.swift) | Uses CoreList presented frames for hit tests, cancels selection on lift and handles folder taps. |
| [ChatListV2PageData.swift](source/submodules/TelegramUI/Components/ChatList/ChatListV2Screen/Sources/ChatListV2PageData.swift) | Projects the current window into grouped rows before generating list items. |
| [ChatSubfolderTests.swift](source/submodules/ChatListUI/Tests/ChatSubfolderTests.swift) | XCTest-compatible checks and standalone Swift entry point under `SUBFOLDER_MODEL_CHECK`. |

A drag originates on a standalone avatar. The payload identifies the coordinator, account/tab scope and peer. The drop delegate checks the current node, last hovered target and membership again on release. A stale target, self-drop or canceled drag must leave state unchanged. Secret chats, spam, promotions and thread rows are excluded. The source and target need to be present in the active window for a drag.

## Local state

The key is `ChatListUI.subfolders.v1.<accountRecordId>.<filterId-or-all>` in UserDefaults. The suffix version describes the stored schema. UI V2 uses the same schema. JSON stores a UUID, a trimmed title of at most 24 characters and ordered Int64 peer IDs for each folder. No chat bodies are written to this store. Folder names and identifiers remain local and are not automatically cleared at logout.

A peer may occur once per scope. A folder requires at least two members. Its visible position follows the newest loaded eligible member. Offscreen members remain in storage. Counts and the add picker depend on the loaded window. If no member is loaded the folder disappears from the current projection. Telegram’s list editing mode exposes individual chats. New strings use the system language, with Russian and English variants.

## Test host

The [Bazel target](tests/ChatListHarness/BUILD) is based on ComposerHarness. [main.m](tests/ChatListHarness/Main/main.m) names the harness application and delegate explicitly to avoid collisions with TelegramUI. [AppDelegate.swift](tests/ChatListHarness/Sources/AppDelegate.swift) seeds Cat, Pepe, Dog, Penguin, Digital Nomads and 16Bit Team, clears initial root list gaps on the disposable account and passes layout updates to ChatListV2Screen.

[HarnessAccount.swift](tests/ChatListHarness/AppContext/HarnessAccount.swift) creates a temporary account. [HarnessAccountContext.swift](tests/ChatListHarness/AppContext/HarnessAccountContext.swift) and [HarnessSharedAccountContext.swift](tests/ChatListHarness/AppContext/HarnessSharedAccountContext.swift) implement the subset of services needed for this test. A fresh record ID on launch means the harness cannot prove persistence across launches. Generated stubs intentionally trap on unsupported calls. Full conversation navigation, previews, media and calls are out of scope. The test overlay suppresses row previews only for `org.telegram.ChatListHarness`. ComposerHarness itself remains untouched.

The recorded build used Make.py. The included launcher invokes the configured Bazel binary directly. It has not been executed on macOS in this packaging pass. The host layout and preview guards were reconstructed from the available snapshot and debugging results. Their byte-for-byte identity with the recorded build is unknown.

## Regression checklist for the packaged version

- [ ] Drag Cat onto Pepe. Confirm one folder and four remaining standalone rows.
- [ ] Drag Dog onto the folder. Confirm three unique members. Release Penguin over empty space and confirm no change.
- [ ] Open the folder, select Edit Chats and move Dog to the top. Close and reopen the panel.
- [ ] Rename the folder, submit the name, then try a blank name and a name longer than 24 characters.
- [ ] Return one chat to the list. Remove another and confirm that the two remaining standalone chats reappear without duplicates.
- [ ] Create a new folder, add from the picker, then ungroup. Confirm all six original chats are visible.
- [ ] Check dark mode, Reduce Motion, rotation and large text. Verify that scrolling and swipe actions still work.
- [ ] In a full client, check tab/account isolation, relaunch persistence, live updates, normal conversation navigation and long-press text previews. Repeat on the legacy list and a physical device.

For review, keep `support/harness.patch` out of the client change. The two direct Postbox imports remain a migration item. The separate importer patch makes those exceptions explicit. Do not include local-development.json, profiles, generated projects, build logs or backup directories in submissions.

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

Use a **separate clean checkout** at the revision recorded in `BASE_COMMIT`. The example assumes sibling directories named `telegram-chat-subfolders` and `Telegram-iOS`. If your local checkout already has an earlier patch, use the isolated check first. Do not apply the patch over your working copy or copy the source snapshots on top of it.

```bash
cd Telegram-iOS
PKG="$(cd ../telegram-chat-subfolders && pwd)"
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
