![Chat Subfolders for Telegram iOS](media/Cover.png)

# Chat Subfolders for Telegram iOS

Drag one chat onto another to create a folder right in your chat list. Keep project teams, weekend plans or family chats together without adding another tab.

**[Watch the concept · 13 s](media/Concept.mp4)** · [Simulator recording](media/Simulator.mp4) · [Swift patch](changes.patch) · [На русском](README.ru.md)

<p align="center">
  <a href="media/Concept.mp4"><img src="media/Demo.gif" width="280" alt="Design animation showing a chat dragged onto another to create Friends, followed by a third chat and reordering"></a>
</p>

## How it works

- **Create** a folder by holding a chat avatar and dropping it onto another chat.
- **Add** a conversation by dragging its avatar onto the folder.
- **Organize** the folder from the **…** menu. Rename it, reorder chats, remove a member or ungroup everything.

Folders are local to each account and tab. They support one level of grouping and leave messages and server filters unchanged.

## Native prototype

An earlier build ran in Telegram’s own `ChatListV2Screen` with six fictional chats on an iPhone 18 Pro simulator running iOS 27.3. The recording shows creation, adding, reordering and removal. The animation above illustrates the design. The latest UI revision still needs a simulator build.

[Setup and testing](IMPLEMENTATION.md#check-or-apply) · [Source map](IMPLEMENTATION.md) · [Base commit](BASE_COMMIT) · [Tests](tests/)

Independent concept by **Oleg Indd** · Based on [Telegram iOS 13.5](https://github.com/TelegramMessenger/Telegram-iOS/tree/4334a025cfdfcbf10ed5d98d5f07914797e7c19f)
