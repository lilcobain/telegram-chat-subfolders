import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode
import Postbox
import LocalizedPeerData
import PresentationDataUtils
import TelegramStringFormatting

struct ChatSubfolderMember: Equatable {
    let peer: EnginePeer
    let unread: Int
    private var previewSource: (EngineRenderedPeer, EngineMessage)?

    static func == (lhs: Self, rhs: Self) -> Bool {
        return lhs.peer == rhs.peer && lhs.unread == rhs.unread &&
            lhs.previewSource?.1.id == rhs.previewSource?.1.id &&
            lhs.previewSource?.1.stableVersion == rhs.previewSource?.1.stableVersion
    }
    var id: Int64 { return peer.id.toInt64() }

    static func eligible(_ peer: EnginePeer) -> Bool {
        return !peer.isDeleted && peer.id.namespace != Namespaces.Peer.SecretChat
    }

    init(peer: EnginePeer, unread: Int) {
        self.peer = peer
        self.unread = unread
    }

    init?(_ entry: ChatListNodeEntry.PeerEntryData) {
        guard case .chatList = entry.index, entry.threadInfo == nil, entry.promoInfo == nil,
              !entry.isSpam, !entry.isSideListAllThreadsItem, !entry.editing,
              let peer = entry.peer.peer, Self.eligible(peer) else { return nil }
        self.peer = peer
        self.unread = max(0, Int(entry.readState?.count ?? 0))
        if let message = entry.messages.last {
            self.previewSource = (entry.peer, message)
        }
    }

    // Format only visible cells using Telegram's own content restrictions.
    // A plain label cannot draw spoiler masks. Omit the preview in that case.
    func preview(context: AccountContext, presentation: ChatListPresentationData) -> String? {
        guard let (rendered, message) = previewSource else { return nil }
        let result = chatListItemStrings(strings: presentation.strings, nameDisplayOrder: presentation.nameDisplayOrder, dateTimeFormat: presentation.dateTimeFormat, contentSettings: context.currentContentSettings.with { $0 }, messages: [message], chatPeer: rendered, accountPeerId: context.account.peerId)
        guard result.spoilers?.isEmpty != false, !result.messageText.isEmpty else { return nil }
        return result.messageText.replacingOccurrences(of: "\n", with: " ")
    }

    func name(_ presentation: ChatListPresentationData) -> String {
        return peer.displayTitle(strings: presentation.strings, displayOrder: presentation.nameDisplayOrder)
    }
}

struct ChatSubfolderRow: Equatable {
    let folder: ChatSubfolder
    let members: [ChatSubfolderMember]

    // Entries are ordered oldest first. Keep the newest eligible index for sorting
    // and paging, but give the folder its own stable id and a different ListViewItem.
    static func project(_ entries: [ChatListNodeEntry], using state: ChatSubfolderState) -> [ChatListNodeEntry] {
        var byPeer: [Int64: (Int, ChatSubfolderMember)] = [:]
        for (index, entry) in entries.enumerated() {
            if case let .PeerEntry(data) = entry, let member = ChatSubfolderMember(data) {
                byPeer[member.id] = (index, member)
            }
        }
        var result: [ChatListNodeEntry?] = entries.map { Optional($0) }
        for placement in state.placements(byPeer.mapValues({ $0.0 })) {
            guard case var .PeerEntry(data) = entries[placement.anchor] else { continue }
            for index in placement.hidden { result[index] = nil }
            let members = placement.folder.members.compactMap { byPeer[$0]?.1 }
            data.subfolder = ChatSubfolderRow(folder: placement.folder, members: members)
            result[placement.anchor] = .PeerEntry(data)
        }
        return result.compactMap { $0 }
    }
}

final class ChatSubfolderItem: ListViewItem {
    var neighborDescriptor: AnyEquatable { return AnyEquatable.noNeighborInfluence }
    let selectable = true
    let approximateHeight: CGFloat = 76
    let context: AccountContext
    let presentation: ChatListPresentationData
    let row: ChatSubfolderRow
    private let interaction: ChatListNodeInteraction

    init(context: AccountContext, presentation: ChatListPresentationData, row: ChatSubfolderRow, interaction: ChatListNodeInteraction) {
        self.context = context
        self.presentation = presentation
        self.row = row
        self.interaction = interaction
    }

    func selected(listView: ListView) {
        listView.clearHighlightAnimated(true)
        interaction.subfolderDrag?.open(row.folder.id)
    }

    func layout(_ params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: 76), insets: .zero)
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        Queue.mainQueue().async {
            let node = ChatSubfolderItemNode()
            node.contentSize = self.layout(params).contentSize
            node.insets = .zero
            completion(node, { (nil, { _ in node.configure(self, params) }) })
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            let target = node() as? ChatSubfolderItemNode
            completion(self.layout(params), { _ in target?.configure(self, params) })
        }
    }
}

final class ChatSubfolderItemNode: ListViewItemNode {
    private(set) var row: ChatSubfolderRow?
    private let titleLabel = UILabel()
    private let subtitle = UILabel()
    private let countLabel = UILabel()
    private let badge = UILabel()
    private let separator = UIView()
    private let mosaic = UIView()
    var folderIconView: UIView { return mosaic }
    private let avatars = (0..<4).map { _ in AvatarNode(font: avatarPlaceholderFont(size: 10)) }

    required init() {
        super.init(layerBacked: false)
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        for child in [separator, mosaic, titleLabel, subtitle, countLabel, badge] {
            child.isUserInteractionEnabled = false
            self.view.addSubview(child)
        }
        mosaic.layer.cornerRadius = 18
        mosaic.layer.cornerCurve = .continuous
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        subtitle.font = .systemFont(ofSize: 15)
        countLabel.font = .systemFont(ofSize: 13, weight: .medium)
        badge.font = .systemFont(ofSize: 13, weight: .semibold)
        badge.textAlignment = .center
        badge.layer.cornerRadius = 10
        badge.clipsToBounds = true
        for avatar in avatars { mosaic.addSubview(avatar.view) }
    }

    override func layoutForParams(_ params: ListViewItemLayoutParams, item: ListViewItem, neighbors: ListViewItemNeighbors) {
        if let folder = item as? ChatSubfolderItem { configure(folder, params) }
    }

    func configure(_ item: ChatSubfolderItem, _ params: ListViewItemLayoutParams) {
        let theme = item.presentation.theme
        let data = item.row
        self.row = data
        self.contentSize = item.layout(params).contentSize
        self.insets = .zero
        self.backgroundColor = theme.chatList.itemBackgroundColor
        let left = params.leftInset + 10
        let right = params.width - params.rightInset - 13
        let x = left + 70
        mosaic.frame = CGRect(x: left, y: 8, width: 60, height: 60)
        mosaic.backgroundColor = theme.chatList.messageTextColor.withAlphaComponent(0.10)
        for (i, avatar) in avatars.enumerated() {
            let frame = CGRect(x: 5 + (i % 2) * 26, y: (data.members.count == 2 ? 17 : 5) + (i / 2) * 26, width: 24, height: 24)
            avatar.frame = frame
            avatar.isHidden = i >= data.members.count
            if i < data.members.count {
                avatar.setPeer(context: item.context, theme: theme, peer: data.members[i].peer, overrideImage: nil, emptyColor: theme.list.mediaPlaceholderColor, synchronousLoad: false)
            }
        }
        separator.backgroundColor = theme.chatList.itemSeparatorColor
        separator.frame = CGRect(x: x, y: 76 - 1 / UIScreen.main.scale, width: max(0, right - x), height: 1 / UIScreen.main.scale)
        titleLabel.text = data.folder.title
        titleLabel.textColor = theme.chatList.titleColor
        countLabel.textColor = theme.chatList.messageTextColor
        countLabel.text = SubfolderText.count(data.folder.members.count)
        countLabel.sizeToFit()
        countLabel.frame = CGRect(x: right - countLabel.bounds.width, y: 13, width: countLabel.bounds.width, height: 22)
        titleLabel.frame = CGRect(x: x, y: 12, width: max(0, countLabel.frame.minX - x - 8), height: 23)
        let unread = data.members.reduce(0) { $0 + $1.unread }
        badge.text = String(unread)
        badge.textColor = theme.chatList.unreadBadgeActiveTextColor
        badge.backgroundColor = theme.chatList.unreadBadgeActiveBackgroundColor
        badge.isHidden = unread == 0
        badge.sizeToFit()
        let w = unread > 0 ? max(20, badge.bounds.width + 10) : 0
        badge.frame = CGRect(x: right - w, y: 41, width: w, height: 20)
        subtitle.textColor = theme.chatList.messageTextColor
        subtitle.text = data.members.map { $0.name(item.presentation) }.joined(separator: ", ")
        subtitle.frame = CGRect(x: x, y: 39, width: max(0, right - x - w - 6), height: 23)
        self.view.accessibilityIdentifier = "ChatSubfolders.Row"
        self.accessibilityLabel = [titleLabel.text, countLabel.text, subtitle.text].compactMap { $0 }.joined(separator: ", ")
        self.accessibilityValue = unread > 0 ? String(unread) : nil
    }
}
