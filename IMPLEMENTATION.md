# Engineering notes

[Overview and setup](README.md) · [File manifest](files.txt)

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
