import Foundation

// Chat Subfolders. The model deliberately has no dependency on the UI or network.
struct ChatSubfolder: Codable, Equatable {
    let id: UUID
    var title: String
    var members: [Int64]
}

struct ChatSubfolderState: Codable, Equatable {
    private(set) var folders: [ChatSubfolder] = []

    func folder(containing peer: Int64) -> ChatSubfolder? {
        return folders.first { $0.members.contains(peer) }
    }

    var valid: Bool {
        var ids = Set<UUID>()
        var peers = Set<Int64>()
        for folder in folders {
            guard ids.insert(folder.id).inserted, folder.members.count >= 2,
                  !folder.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, folder.title.count <= 24 else { return false }
            for peer in folder.members {
                guard peers.insert(peer).inserted else { return false }
            }
        }
        return true
    }

    // Input indices refer to Telegram's ascending chat list. A missing page is
    // never a membership deletion. Keep all decisions independent of UI nodes.
    func placements(_ indices: [Int64: Int]) -> [(folder: ChatSubfolder, anchor: Int, hidden: [Int])] {
        return folders.compactMap { folder in
            let positions = folder.members.compactMap { indices[$0] }
            guard let anchor = positions.max() else { return nil }
            return (folder, anchor, positions.filter { $0 != anchor })
        }
    }

    enum DropTarget: Equatable {
        case peer(Int64)
        case folder(UUID)
    }

    // Revalidate against the latest list before committing a drop.
    func drop(source: Int64, hovered: DropTarget?, released: DropTarget?, title: String) -> Operation? {
        guard let released, hovered == released, folder(containing: source) == nil else { return nil }
        switch released {
        case let .peer(target):
            guard source != target, folder(containing: target) == nil else { return nil }
            return .create(source: source, target: target, title: title)
        case let .folder(id):
            guard folders.contains(where: { $0.id == id }) else { return nil }
            return .add(source, to: id)
        }
    }

    enum Operation: Equatable {
        case create(source: Int64, target: Int64, title: String)
        case add(Int64, to: UUID)
        case rename(UUID, String)
        case move(UUID, peer: Int64, to: Int)
        case remove(UUID, peer: Int64)
        case ungroup(UUID)
    }

    private func clean(_ title: String) -> String {
        return String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
    }

    // Reject stale gestures instead of retargeting them after a concurrent edit.
    @discardableResult mutating func apply(_ operation: Operation) -> Bool {
        switch operation {
        case let .create(source, target, title):
            let name = clean(title)
            guard source != target, !name.isEmpty, folder(containing: source) == nil,
                  folder(containing: target) == nil else { return false }
            folders.append(ChatSubfolder(id: UUID(), title: name, members: [target, source]))
        case let .add(peer, id):
            guard folder(containing: peer) == nil, let i = folders.firstIndex(where: { $0.id == id }) else { return false }
            folders[i].members.append(peer)
        case let .rename(id, title):
            let name = clean(title)
            guard !name.isEmpty, let i = folders.firstIndex(where: { $0.id == id }),
                  name != folders[i].title else { return false }
            folders[i].title = name
        case let .move(id, peer, to):
            guard let i = folders.firstIndex(where: { $0.id == id }),
                  let from = folders[i].members.firstIndex(of: peer),
                  folders[i].members.indices.contains(to), from != to else { return false }
            folders[i].members.remove(at: from)
            folders[i].members.insert(peer, at: to)
        case let .remove(id, peer):
            guard let i = folders.firstIndex(where: { $0.id == id }),
                  let j = folders[i].members.firstIndex(of: peer) else { return false }
            if folders[i].members.count == 2 {
                folders.remove(at: i)
            } else {
                folders[i].members.remove(at: j)
            }
        case let .ungroup(id):
            guard let i = folders.firstIndex(where: { $0.id == id }) else { return false }
            folders.remove(at: i)
        }
        return true
    }
}
