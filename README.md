# Telegram Chat Subfolders

A UX concept for Telegram iOS that introduces nested chat folders through intuitive drag-and-drop interactions.

## Concept

Organize conversations directly within the chat list by dragging one chat onto another, inspired by the familiar folder interaction on iOS.

## Features

- Drag and drop chats to create subfolders.
- Add conversations to existing subfolders.
- Rename and reorganize subfolders.
- Reorder conversations within a subfolder.
- Ungroup conversations without deleting chats.
- Maintain independent grouping within chat tabs.
- Preserve folder organization locally.

## Implementation

The proposed implementation is written in Swift and targets Telegram's native iOS chat list architecture, including ChatListV2Screen and ChatListControllerImpl.

## Repository Structure

- `changes.patch` — Integration patch.
- `BASE_COMMIT` — Target Telegram iOS revision.
- `IMPLEMENTATION.md` — Technical documentation.
- `verify.sh` — Verification and installation utility.
- `files.txt` — Modified source files.

## Integration

From the directory containing the integration patch:

```bash
git clone --recursive https://github.com/TelegramMessenger/Telegram-iOS.git
git -C Telegram-iOS checkout "$(cat BASE_COMMIT)"
git -C Telegram-iOS submodule update --init --recursive
git -C Telegram-iOS apply --check "$PWD/changes.patch"
git -C Telegram-iOS apply "$PWD/changes.patch"
```

Follow the official Telegram iOS build instructions to compile and run the modified client.

## Development Status

- Swift syntax validation: passed.
- Subfolder model tests: passed.
- Patch application: verified.
- Full client compilation: pending.
- Runtime interaction testing: pending.

Subfolder organization is currently designed for local persistence. Cross-device synchronization is outside the current implementation scope.

## Disclaimer

An independent Telegram UX concept. Not affiliated with or endorsed by Telegram.
