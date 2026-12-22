import Foundation
import UIKit
import AccountContext
import TelegramCore
import TelegramPresentationData
import AvatarNode
import Display

enum SubfolderText {
    private static var ru: Bool { return Locale.preferredLanguages.first?.hasPrefix("ru") == true }
    static var newFolder: String { return ru ? "Новая папка" : "New Folder" }
    static var create: String { return ru ? "Создать папку" : "Create Folder" }
    static var add: String { return ru ? "Добавить чаты" : "Add Chats" }
    static var ungroup: String { return ru ? "Разгруппировать" : "Ungroup Chats" }
    static var actions: String { return ru ? "Действия с папкой" : "Folder Actions" }
    static var edit: String { return ru ? "Изменить чаты" : "Edit Chats" }
    static var done: String { return ru ? "Готово" : "Done" }
    static var rename: String { return ru ? "Переименовать" : "Rename" }
    static var close: String { return ru ? "Закрыть" : "Close" }
    static var back: String { return ru ? "Назад" : "Back" }
    static var remove: String { return ru ? "Вернуть чат в список" : "Return chat to list" }
    static var missing: String { return ru ? "Чат вне загруженного списка" : "Chat outside the loaded list" }
    static var empty: String { return ru ? "Нет доступных чатов в загруженном списке" : "No other chats in the loaded list" }
    static func addTo(_ name: String) -> String { return (ru ? "Добавить в «" : "Add to “") + name + (ru ? "»" : "”") }
    static func count(_ n: Int) -> String {
        if !ru { return "\(n) chats" }
        let suffix = (11...14).contains(n % 100) ? "чатов" : n % 10 == 1 ? "чат" : (2...4).contains(n % 10) ? "чата" : "чатов"
        return "\(n) \(suffix)"
    }
}

private final class SubfolderMemberCell: UITableViewCell {
    let avatar = AvatarNode(font: avatarPlaceholderFont(size: 18))
    let name = UILabel()
    let details = UILabel()
    let releaseButton = UIButton(type: .system)
    var onRelease: (() -> Void)?

    init() {
        super.init(style: .default, reuseIdentifier: "member")
        name.font = .systemFont(ofSize: 16, weight: .semibold)
        details.font = .systemFont(ofSize: 13)
        releaseButton.setImage(UIImage(systemName: "minus"), for: .normal)
        releaseButton.tintColor = .systemRed
        releaseButton.accessibilityLabel = SubfolderText.remove
        releaseButton.addTarget(self, action: #selector(releaseMember), for: .touchUpInside)
        contentView.addSubview(avatar.view)
        contentView.addSubview(name)
        contentView.addSubview(details)
        contentView.addSubview(releaseButton)
        selectedBackgroundView = UIView()
    }

    required init?(coder: NSCoder) { return nil }

    @objc private func releaseMember() { onRelease?() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = contentView.bounds.width
        avatar.frame = CGRect(x: 10, y: 10, width: 48, height: 48)
        releaseButton.frame = CGRect(x: width - 44, y: 12, width: 44, height: 44)
        let available = max(0, width - 68 - (releaseButton.isHidden ? 10 : 45))
        name.frame = CGRect(x: 66, y: details.text?.isEmpty == false ? 13 : 23, width: available, height: 22)
        details.frame = CGRect(x: 66, y: 36, width: available, height: 18)
    }
}

final class ChatSubfolderPanel: UIView, UITableViewDelegate, UITableViewDataSource, UITextFieldDelegate {
    private weak var coordinator: ChatFolderDragCoordinator?
    private let context: AccountContext
    private let presentation: ChatListPresentationData
    private var folder: ChatSubfolder
    private var picking = false
    private var options: [ChatSubfolderMember] = []
    private var loaded: [Int64: ChatSubfolderMember] = [:]
    private let dim = UIButton(type: .custom)
    private let card = UIView()
    private let cardMaterial = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    private let name = UITextField()
    private let folderIcon = UIImageView(image: UIImage(systemName: "folder.fill"))
    private let renameButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)
    private let table = UITableView(frame: .zero, style: .plain)
    private let addButton = UIButton(type: .system)
    private let ungroupButton = UIButton(type: .system)
    private var keyboard: CGRect = .zero
    private var closing = false
    private var openingOrigin: CGRect?
    private var managing = false

    init(coordinator: ChatFolderDragCoordinator, folder: ChatSubfolder, context: AccountContext, presentation: ChatListPresentationData) {
        self.coordinator = coordinator
        self.folder = folder
        self.context = context
        self.presentation = presentation
        super.init(frame: .zero)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        accessibilityViewIsModal = true
        let theme = presentation.theme
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: theme.overallDarkAppearance ? .dark : .light))
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        blur.frame = bounds
        addSubview(blur)
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.08)
        dim.addTarget(self, action: #selector(close), for: .touchUpInside)
        addSubview(dim)
        card.backgroundColor = theme.list.blocksBackgroundColor.withAlphaComponent(UIAccessibility.isReduceTransparencyEnabled ? 1 : 0.25)
        cardMaterial.isHidden = UIAccessibility.isReduceTransparencyEnabled
        cardMaterial.isUserInteractionEnabled = false
        cardMaterial.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        card.addSubview(cardMaterial)
        card.layer.cornerRadius = 34
        card.layer.cornerCurve = .continuous
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.white.withAlphaComponent(theme.overallDarkAppearance ? 0.1 : 0.72).cgColor
        folderIcon.contentMode = .scaleAspectFit
        folderIcon.tintColor = theme.list.itemAccentColor
        card.addSubview(folderIcon)
        card.clipsToBounds = true
        addSubview(card)

        name.delegate = self
        name.returnKeyType = .done
        name.font = .systemFont(ofSize: 21, weight: .semibold)
        name.textColor = theme.chatList.titleColor
        name.accessibilityIdentifier = "ChatSubfolders.Title"
        renameButton.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        renameButton.accessibilityLabel = SubfolderText.actions
        updateMenu()
        renameButton.showsMenuAsPrimaryAction = true
        for button in [renameButton, closeButton] {
            button.backgroundColor = theme.chatList.itemBackgroundColor
            button.tintColor = theme.chatList.titleColor
            button.layer.cornerRadius = 19
            card.addSubview(button)
        }
        name.clearButtonMode = .whileEditing
        name.accessibilityLabel = SubfolderText.newFolder
        name.text = folder.title
        card.addSubview(name)
        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.accessibilityLabel = SubfolderText.close
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        table.backgroundColor = theme.chatList.itemBackgroundColor
        table.separatorColor = theme.chatList.itemSeparatorColor
        table.rowHeight = 68
        table.layer.cornerRadius = 21
        table.layer.cornerCurve = .continuous
        table.accessibilityIdentifier = "ChatSubfolders.Members"
        for button in [addButton, ungroupButton] {
            button.backgroundColor = theme.chatList.itemBackgroundColor
            button.layer.cornerRadius = 20
            button.layer.cornerCurve = .continuous
            button.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        }
        table.separatorInset = UIEdgeInsets(top: 0, left: 66, bottom: 0, right: 0)
        table.delegate = self
        table.dataSource = self
        table.allowsSelectionDuringEditing = true
        table.keyboardDismissMode = .onDrag
        card.addSubview(table)
        addButton.accessibilityIdentifier = "ChatSubfolders.Add"
        addButton.addTarget(self, action: #selector(togglePicker), for: .touchUpInside)
        card.addSubview(addButton)
        ungroupButton.contentHorizontalAlignment = .center
        ungroupButton.setTitle(SubfolderText.ungroup, for: .normal)
        ungroupButton.setTitleColor(.systemRed, for: .normal)
        ungroupButton.addTarget(self, action: #selector(ungroup), for: .touchUpInside)
        card.addSubview(ungroupButton)
        tintColor = theme.list.itemAccentColor
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    required init?(coder: NSCoder) { return nil }
    deinit { NotificationCenter.default.removeObserver(self) }

    private func updateMenu() {
        renameButton.menu = UIMenu(children: [
            UIAction(title: SubfolderText.rename, image: UIImage(systemName: "pencil")) { [weak self] _ in self?.beginRename() },
            UIAction(title: SubfolderText.add, image: UIImage(systemName: "plus")) { [weak self] _ in self?.togglePicker() },
            UIAction(title: managing ? SubfolderText.done : SubfolderText.edit, image: UIImage(systemName: "line.3.horizontal")) { [weak self] _ in self?.toggleManaging() },
            UIAction(title: SubfolderText.ungroup, image: UIImage(systemName: "folder.badge.minus"), attributes: .destructive) { [weak self] _ in self?.ungroup() }
        ])
    }

    @objc private func toggleManaging() {
        managing.toggle()
        updateMenu()
        refresh()
    }

    @objc private func beginRename() {
        name.becomeFirstResponder()
        name.selectAll(nil)
    }

    @objc private func keyboardChanged(_ note: Notification) {
        keyboard = note.name == UIResponder.keyboardWillHideNotification ? .zero :
            ((note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .zero)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        dim.frame = bounds
        var safe = bounds.inset(by: safeAreaInsets).insetBy(dx: 12, dy: 8)
        if keyboard != .zero, let window {
            let top = convert(window.convert(keyboard, from: nil as UIWindow?), from: window).minY
            safe.size.height = min(safe.height, max(54, top - safe.minY - 8))
        }
        let w = max(0, min(420, safe.width))
        let count = picking ? max(1, options.count) : folder.members.count
        let compact = safe.height < 202
        let actions: CGFloat = compact ? 0 : (picking ? 70 : 12)
        let h = max(0, min(safe.height, 64 + CGFloat(count) * 68 + actions))
        card.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        card.center = CGPoint(x: safe.midX, y: safe.midY)
        cardMaterial.frame = card.bounds
        folderIcon.isHidden = true
        name.frame = CGRect(x: 20, y: 8, width: max(0, w - (picking ? 77 : 120)), height: 44)
        renameButton.frame = CGRect(x: w - 96, y: 11, width: 38, height: 38)
        renameButton.isHidden = picking
        closeButton.frame = CGRect(x: w - 52, y: 11, width: 38, height: 38)
        let body = max(0, h - 64 - actions)
        let width = max(0, w - 28)
        table.frame = CGRect(x: 14, y: 60, width: width, height: body)
        addButton.isHidden = compact || !picking
        ungroupButton.isHidden = true
        addButton.frame = CGRect(x: 14, y: 69 + body, width: width, height: 53)
        ungroupButton.frame = CGRect(x: 14, y: 131 + body, width: width, height: 53)
    }

    private func collapsedTransform() -> CGAffineTransform {
        guard let origin = openingOrigin, card.bounds.width > 0, card.bounds.height > 0 else {
            return CGAffineTransform(scaleX: 0.83, y: 0.83)
        }
        let scale = min(origin.width / card.bounds.width, origin.height / card.bounds.height)
        return CGAffineTransform(translationX: origin.midX - card.center.x, y: origin.midY - card.center.y).scaledBy(x: scale, y: scale)
    }

    func show(in host: UIView, origin: CGRect? = nil) {
        openingOrigin = origin
        frame = host.bounds
        host.addSubview(self)
        refresh()
        layoutIfNeeded()
        alpha = 0
        if !UIAccessibility.isReduceMotionEnabled { card.transform = collapsedTransform() }
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0, options: [], animations: {
            self.alpha = 1
            self.card.transform = .identity
        }, completion: { _ in UIAccessibility.post(notification: .screenChanged, argument: self.name) })
    }

    @objc func close() {
        guard !closing else { return }
        closing = true
        endEditing(true)
        isUserInteractionEnabled = false
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.22, animations: {
            self.alpha = 0
            if !UIAccessibility.isReduceMotionEnabled { self.card.transform = self.collapsedTransform() }
        }, completion: { _ in
            self.removeFromSuperview()
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        })
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    private func refresh() {
        guard let coordinator, let latest = coordinator.folder(folder.id) else { close(); return }
        folder = latest
        loaded.removeAll()
        for member in coordinator.members(folder) { loaded[member.id] = member }
        if !picking {
            for id in folder.members where loaded[id] == nil {
                coordinator.resolve(id, folderId: folder.id) { [weak self] value in
                    guard let self, !self.closing, !self.picking, self.folder.members.contains(id) else { return }
                    self.loaded[id] = value
                    if !self.table.isTracking && !self.table.isDragging { self.table.reloadData() }
                }
            }
        }
        options = picking ? coordinator.candidates : []
        name.isEnabled = !picking
        name.text = picking ? SubfolderText.add : folder.title
        addButton.setImage(UIImage(systemName: picking ? "chevron.left" : "plus"), for: .normal)
        addButton.contentHorizontalAlignment = .center
        addButton.setTitle("  " + (picking ? SubfolderText.back : SubfolderText.add), for: .normal)
        ungroupButton.isHidden = true
        table.setEditing(managing && !picking, animated: false)
        table.reloadData()
        table.setContentOffset(.zero, animated: false)
        setNeedsLayout()
    }

    @objc private func togglePicker() {
        endEditing(true)
        picking.toggle()
        refresh()
    }

    @objc private func ungroup() {
        endEditing(true)
        if coordinator?.commit(.ungroup(folder.id)) == true { close() }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        guard !picking else { return }
        if let value = textField.text, value != folder.title,
           coordinator?.commit(.rename(folder.id, value)) == true,
           let updated = coordinator?.folder(folder.id) {
            folder = updated
        }
        textField.text = folder.title
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return picking ? max(1, options.count) : folder.members.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = (tableView.dequeueReusableCell(withIdentifier: "member") as? SubfolderMemberCell) ?? SubfolderMemberCell()
        let theme = presentation.theme
        cell.backgroundColor = theme.chatList.itemBackgroundColor
        cell.selectedBackgroundView?.backgroundColor = theme.list.itemAccentColor.withAlphaComponent(0.12)
        cell.name.textColor = theme.chatList.titleColor
        cell.details.textColor = theme.chatList.messageTextColor
        cell.showsReorderControl = managing && !picking
        cell.releaseButton.isHidden = picking || !managing
        let member: ChatSubfolderMember?
        if picking {
            member = options.indices.contains(indexPath.row) ? options[indexPath.row] : nil
            cell.onRelease = nil
        } else {
            let id = folder.members[indexPath.row]
            member = loaded[id]
            cell.onRelease = { [weak self] in
                guard let self else { return }
                self.endEditing(true)
                if self.coordinator?.commit(.remove(self.folder.id, peer: id)) == true { self.refresh() }
            }
        }
        cell.avatar.isHidden = member == nil
        if let member {
            cell.name.text = member.name(presentation)
            cell.details.text = member.preview(context: context, presentation: presentation)
                ?? (member.unread > 0 ? presentation.strings.VoiceOver_Chat_UnreadMessages(Int32(clamping: member.unread)) : nil)
            cell.avatar.setPeer(context: context, theme: theme, peer: member.peer, overrideImage: nil, emptyColor: theme.list.mediaPlaceholderColor, synchronousLoad: false)
        } else {
            cell.name.text = picking ? SubfolderText.empty : SubfolderText.missing
            cell.details.text = nil
        }
        cell.setNeedsLayout()
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        endEditing(true)
        if picking {
            guard options.indices.contains(indexPath.row) else { return }
            if coordinator?.commit(.add(options[indexPath.row].id, to: folder.id)) == true { picking = false }
            refresh()
        } else {
            coordinator?.enter(folder.members[indexPath.row], folderId: folder.id)
        }
    }

    func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle { return .none }
    func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool { return false }
    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { return managing && !picking }

    func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        guard sourceIndexPath != destinationIndexPath, managing, !picking else { return }
        let peer = folder.members[sourceIndexPath.row]
        if coordinator?.commit(.move(folder.id, peer: peer, to: destinationIndexPath.row)) == true,
           let updated = coordinator?.folder(folder.id) {
            folder = updated
        } else {
            DispatchQueue.main.async { [weak self] in self?.refresh() }
        }
    }
}
