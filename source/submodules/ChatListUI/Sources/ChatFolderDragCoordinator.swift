import Foundation
import UIKit
import Display
import AsyncDisplayKit
import AccountContext
import TelegramCore
import Postbox
import SwiftSignalKit
import TelegramUIPreferences
import TelegramPresentationData

// Both list backends share this state and the same local drag session. The host
// exposes its *currently displayed* entries in display order (newest first).
public protocol ChatSubfolderList: AnyObject {
    var currentState: ChatListNodeState { get }
    var chatListFilter: ChatListFilter? { get }
    var isUnreadOnly: Bool { get }
    var subfolderEntries: [ChatListNodeEntry] { get }
    func updateState(_ f: (ChatListNodeState) -> ChatListNodeState)
    func openSubfolderPeer(_ peer: EnginePeer)
}

// Keep the UIKit delegates private to ChatListUI. Neither backend owns a second
// copy of the folder data. All UI closures capture the page/controller weakly.
public final class ChatSubfolderBinding {
    private let drag: ChatFolderDragCoordinator

    public init(context: AccountContext, list: ChatSubfolderList, surface: UIView, interaction: ChatListNodeInteraction, container: @escaping () -> UIView?, nodeAt: @escaping (CGPoint) -> ListViewItemNode?, began: @escaping () -> Void = {}) {
        self.drag = ChatFolderDragCoordinator(context: context, list: list, surface: surface, container: container, nodeAt: nodeAt, began: began)
        interaction.subfolderDrag = self.drag
        self.drag.bind()
    }

    public func activate(_ item: ListViewItem) -> Bool {
        guard let item = item as? ChatSubfolderItem else { return false }
        self.drag.open(item.row.folder.id)
        return true
    }

    public func reloadScope() { self.drag.reloadScope() }
    public func cancel() { self.drag.cancel() }
}

// Adapted from ChatFolderDrag.patch. One pair of interactions per list handles recycled rows.
// Only localObject carries an identity. Never register a peer, title or message for export.
final class ChatFolderDragCoordinator: NSObject, UIDragInteractionDelegate, UIDropInteractionDelegate {
    private final class Payload {
        weak var owner: ChatFolderDragCoordinator?
        let peerId: Int64
        let scope: String

        init(owner: ChatFolderDragCoordinator, peerId: Int64, scope: String) {
            self.owner = owner
            self.peerId = peerId
            self.scope = scope
        }
    }

    private typealias Target = ChatSubfolderState.DropTarget

    private let context: AccountContext
    private weak var list: ChatSubfolderList?
    private weak var surface: UIView?
    private let container: () -> UIView?
    private let nodeAt: (CGPoint) -> ListViewItemNode?
    private let began: () -> Void
    private weak var panel: ChatSubfolderPanel?
    private var scope = ""
    private var active: Payload?
    private var hovered: Target?
    private let highlight = UIView()
    private weak var targetIcon: UIView?
    private var targetTransform = CGAffineTransform.identity
    private static let changed = Notification.Name("ChatListUI.subfoldersChanged.v1")

    init(context: AccountContext, list: ChatSubfolderList, surface: UIView, container: @escaping () -> UIView?, nodeAt: @escaping (CGPoint) -> ListViewItemNode?, began: @escaping () -> Void) {
        self.context = context
        self.surface = surface
        self.container = container
        self.nodeAt = nodeAt
        self.began = began
        self.list = list
        super.init()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func bind() {
        guard let surface else { return }
        reloadScope()
        let drag = UIDragInteraction(delegate: self)
        drag.isEnabled = true
        surface.addInteraction(drag)
        surface.addInteraction(UIDropInteraction(delegate: self))
        highlight.isUserInteractionEnabled = false
        NotificationCenter.default.addObserver(self, selector: #selector(refresh(_:)), name: Self.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(resigning(_:)), name: UIApplication.willResignActiveNotification, object: nil)
    }

    func reloadScope() {
        guard let list else { return }
        cancel()
        let filter = list.chatListFilter.map { String($0.id) } ?? "all"
        scope = "ChatListUI.subfolders.v1.\(context.account.id.int64).\(filter)"
        setState(read() ?? ChatSubfolderState())
    }

    private func read() -> ChatSubfolderState? {
        guard let data = UserDefaults.standard.data(forKey: scope) else { return ChatSubfolderState() }
        guard let value = try? JSONDecoder().decode(ChatSubfolderState.self, from: data), value.valid else { return nil }
        return value
    }

    private func setState(_ value: ChatSubfolderState) {
        guard let list else { return }
        let filterId = list.chatListFilter?.id
        guard list.currentState.subfolders != value || list.currentState.subfolderFilterId != filterId else { return }
        list.updateState { current in
            var updated = current
            updated.subfolders = value
            updated.subfolderFilterId = filterId
            return updated
        }
    }

    @objc private func refresh(_ note: Notification) {
        guard let key = note.object as? String, key == scope, let state = read() else { return }
        if list?.currentState.subfolders != state {
            cancel()
            setState(state)
        }
    }

    private var available: Bool {
        guard let list, !list.currentState.editing, list.currentState.peerIdWithRevealedOptions == nil,
              let window = surface?.window, container()?.window === window else { return false }
        return list.currentState.subfolderFilterId == list.chatListFilter?.id
    }

    @discardableResult
    func commit(_ operation: ChatSubfolderState.Operation) -> Bool {
        guard available, let list, var next = read(), next == list.currentState.subfolders else { return false }
        switch operation {
        case let .create(source, target, _):
            guard standalone(source) != nil, standalone(target) != nil else { return false }
        case let .add(peer, to: id):
            guard standalone(peer) != nil, next.folders.contains(where: { $0.id == id }) else { return false }
        default:
            break
        }
        guard next.apply(operation), next.valid, let data = try? JSONEncoder().encode(next) else { return false }
        UserDefaults.standard.set(data, forKey: scope)
        setState(next)
        NotificationCenter.default.post(name: Self.changed, object: scope)
        return true
    }

    var candidates: [ChatSubfolderMember] {
        guard let list else { return [] }
        let grouped = Set(list.currentState.subfolders.folders.flatMap { $0.members })
        return list.subfolderEntries.compactMap { entry -> ChatSubfolderMember? in
            guard case let .PeerEntry(data) = entry, data.subfolder == nil,
                  let member = ChatSubfolderMember(data), !grouped.contains(member.id) else { return nil }
            return member
        }
    }

    private func standalone(_ id: Int64) -> ChatSubfolderMember? {
        guard let list, list.currentState.subfolders.folder(containing: id) == nil else { return nil }
        for entry in list.subfolderEntries {
            if case let .PeerEntry(data) = entry, data.subfolder == nil, data.peer.peerId.toInt64() == id {
                return ChatSubfolderMember(data)
            }
        }
        return nil
    }

    func folder(_ id: UUID) -> ChatSubfolder? {
        return list?.currentState.subfolders.folders.first { $0.id == id }
    }

    func members(_ folder: ChatSubfolder) -> [ChatSubfolderMember] {
        guard let list else { return [] }
        var lookup: [Int64: ChatSubfolderMember] = [:]
        for entry in list.subfolderEntries {
            guard case let .PeerEntry(data) = entry else { continue }
            if let row = data.subfolder {
                for member in row.members { lookup[member.id] = member }
            } else if let member = ChatSubfolderMember(data) {
                lookup[member.id] = member
            }
        }
        return folder.members.compactMap { lookup[$0] }
    }

    func open(_ id: UUID) {
        guard available, let host = container(), let list, let folder = folder(id), panel == nil else { return }
        let sheet = ChatSubfolderPanel(coordinator: self, folder: folder, context: context, presentation: list.currentState.presentationData)
        panel = sheet
        var origin: CGRect? = nil
        if let surface {
            // Locate the visible folder row without relying on a particular list backend.
            var y: CGFloat = 0
            while y < surface.bounds.height {
                if let node = nodeAt(CGPoint(x: surface.bounds.midX, y: surface.bounds.minY + y)) as? ChatSubfolderItemNode, node.row?.folder.id == id {
                    origin = node.folderIconView.convert(node.folderIconView.bounds, to: host)
                    break
                }
                y += 24
            }
        }
        sheet.show(in: host, origin: origin)
    }

    func resolve(_ peerId: Int64, folderId: UUID, completion: @escaping (ChatSubfolderMember) -> Void) {
        guard available, let list, let sheet = panel, folder(folderId)?.members.contains(peerId) == true else { return }
        if let group = folder(folderId), let current = members(group).first(where: { $0.id == peerId }) {
            completion(current)
            return
        }
        let filter = list.chatListFilter
        let unread = list.isUnreadOnly
        let _ = (chatSubfolderLookup(context: context, id: EnginePeer.Id(peerId), filter: filter, unreadOnly: unread)
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { [weak self, weak sheet] result in
            guard let self, let sheet, sheet === self.panel, sheet.superview != nil, self.available,
                  let list = self.list, list.chatListFilter == filter, list.isUnreadOnly == unread,
                  self.folder(folderId)?.members.contains(peerId) == true, let result else { return }
            completion(result)
        })
    }

    func enter(_ peerId: Int64, folderId: UUID) {
        resolve(peerId, folderId: folderId) { [weak self] member in
            self?.panel?.close()
            self?.list?.openSubfolderPeer(member.peer)
        }
    }

    private func peerId(_ row: ChatListItemNode) -> Int64? {
        guard let item = row.item, !item.editing, !item.hasActiveRevealControls,
              item.peerSelection == nil, case .chatList = item.index,
              case let .peer(data) = item.content, data.threadInfo == nil, data.promoInfo == nil,
              !data.isSpam, !data.isSideListAllThreadsItem, let peer = data.peer.peer, ChatSubfolderMember.eligible(peer) else { return nil }
        return peer.id.toInt64()
    }

    func canLift(_ row: ChatListItemNode, at point: CGPoint) -> Bool {
        guard panel == nil, available, row.avatarNode.isNodeLoaded,
              row.avatarNode.view.convert(row.avatarNode.view.bounds, to: row.view).contains(point),
              let id = peerId(row) else { return false }
        return standalone(id) != nil
    }

    private func hit(_ point: CGPoint) -> ListViewItemNode? {
        guard let surface, surface.bounds.contains(point), let window = surface.window,
              let view = window.hitTest(surface.convert(point, to: window), with: nil),
              view === surface || view.isDescendant(of: surface) else { return nil }
        return nodeAt(point)
    }

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] {
        guard let surface else { return [] }
        let point = session.location(in: surface)
        guard let row = hit(point) as? ChatListItemNode, canLift(row, at: surface.convert(point, to: row.view)),
              let id = peerId(row), standalone(id) != nil else { return [] }
        let payload = Payload(owner: self, peerId: id, scope: scope)
        active = payload
        began()
        let item = UIDragItem(itemProvider: NSItemProvider())
        item.localObject = payload
        let image = row.avatarNode.view.snapshotView(afterScreenUpdates: false)
        item.previewProvider = {
            let icon = UIView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
            icon.layer.cornerRadius = 30
            icon.clipsToBounds = true
            image?.frame = icon.bounds
            if let image { icon.addSubview(image) }
            return UIDragPreview(view: icon)
        }
        return [item]
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem, session: UIDragSession) -> UITargetedDragPreview? {
        guard let surface, let row = hit(session.location(in: surface)) as? ChatListItemNode,
              let payload = item.localObject as? Payload, peerId(row) == payload.peerId else { return nil }
        return UITargetedDragPreview(view: row.avatarNode.view)
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionAllowsMoveOperation session: UIDragSession) -> Bool {
        return true
    }

    func dragInteraction(_ interaction: UIDragInteraction, sessionIsRestrictedToDraggingApplication session: UIDragSession) -> Bool {
        return true
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession, didEndWith operation: UIDropOperation) {
        if let value = session.items.first?.localObject as? Payload, value === active {
            active = nil
            clearTarget()
        }
    }

    private func payload(_ session: UIDropSession) -> Payload? {
        guard available, panel == nil, session.localDragSession != nil, session.items.count == 1,
              let value = session.items.first?.localObject as? Payload, value === active,
              value.owner === self, value.scope == scope, standalone(value.peerId) != nil else { return nil }
        return value
    }

    private func destination(_ session: UIDropSession, _ value: Payload) -> (Target, ListViewItemNode)? {
        guard let surface, let node = hit(session.location(in: surface)) else { return nil }
        if let row = node as? ChatSubfolderItemNode, let group = row.row?.folder, folder(group.id) == group {
            return (.folder(group.id), node)
        }
        if let row = node as? ChatListItemNode, let id = peerId(row), id != value.peerId, standalone(id) != nil {
            return (.peer(id), node)
        }
        return nil
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        return payload(session) != nil
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        guard let value = payload(session), let (target, node) = destination(session, value) else {
            clearTarget()
            return UIDropProposal(operation: .cancel)
        }
        if target != hovered || highlight.superview !== node.view {
            clearTarget()
            hovered = target
            // Invisible marker preserves the existing drop validation.
            highlight.frame = .zero
            highlight.isHidden = true
            node.view.addSubview(highlight)
            let icon = (node as? ChatListItemNode)?.avatarNode.view ?? (node as? ChatSubfolderItemNode)?.folderIconView
            if let icon {
                targetIcon = icon
                targetTransform = icon.transform
                if !UIAccessibility.isReduceMotionEnabled {
                    UIView.animate(withDuration: 0.22, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                        icon.transform = self.targetTransform.scaledBy(x: 1.12, y: 1.12)
                    })
                }
            }
            UISelectionFeedbackGenerator().selectionChanged()
        }
        return UIDropProposal(operation: .move)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        defer { clearTarget() }
        guard let list, let value = payload(session), let (target, node) = destination(session, value),
              highlight.superview === node.view,
              let operation = list.currentState.subfolders.drop(source: value.peerId, hovered: hovered, released: target, title: SubfolderText.newFolder) else { return }
        if commit(operation) {
            active = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) { clearTarget() }
    func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: UIDropSession) { clearTarget() }

    private func clearTarget() {
        hovered = nil
        if let icon = targetIcon {
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.16, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: { [targetTransform] in
                icon.transform = targetTransform
            })
        }
        targetIcon = nil
        highlight.removeFromSuperview()
    }

    @objc private func resigning(_ notification: Notification) {
        cancel()
    }

    func cancel() {
        active = nil
        clearTarget()
        panel?.close()
    }
}
