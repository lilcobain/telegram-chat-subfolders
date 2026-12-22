import Foundation
#if SUBFOLDER_MODEL_CHECK
@main
struct ModelCheck {
    static func main() throws {
        try verifySubfolderOperations()
        print("Chat Subfolders model checks passed")
    }
}
#else
import XCTest
@testable import ChatListUI

final class ChatSubfolderTests: XCTestCase {
    func testOperationsAndProjection() throws {
        try verifySubfolderOperations()
    }
}
#endif

private enum SubfolderFailure: Error {
    case unexpectedState(line: UInt)
}

private func checkSubfolder(_ value: Bool, line: UInt = #line) throws {
    if !value { throw SubfolderFailure.unexpectedState(line: line) }
}

private func verifySubfolderOperations() throws {
    let cat: Int64 = 11, frog: Int64 = 22, dog: Int64 = 33
    var a = ChatSubfolderState()
    var b = ChatSubfolderState()
    try checkSubfolder(!a.apply(.create(source: cat, target: cat, title: "Self")))
    try checkSubfolder(a.drop(source: cat, hovered: .peer(frog), released: .peer(dog), title: "Friends") == nil)
    try checkSubfolder(a.drop(source: cat, hovered: nil, released: nil, title: "Friends") == nil)
    try checkSubfolder(a.drop(source: cat, hovered: .peer(cat), released: .peer(cat), title: "Friends") == nil)
    guard let create = a.drop(source: cat, hovered: .peer(frog), released: .peer(frog), title: "Friends") else {
        throw SubfolderFailure.unexpectedState(line: #line)
    }
    try checkSubfolder(a.apply(create))
    let id = a.folders[0].id
    try checkSubfolder(a.folders[0].members == [frog, cat])
    try checkSubfolder(!a.apply(.add(cat, to: id)))
    try checkSubfolder(!a.apply(.create(source: dog, target: frog, title: "Duplicate")))
    try checkSubfolder(a.drop(source: dog, hovered: .peer(frog), released: .peer(frog), title: "Friends") == nil)
    try checkSubfolder(a.drop(source: cat, hovered: .folder(id), released: .folder(id), title: "") == nil)
    guard let add = a.drop(source: dog, hovered: .folder(id), released: .folder(id), title: "") else {
        throw SubfolderFailure.unexpectedState(line: #line)
    }
    try checkSubfolder(a.apply(add))
    try checkSubfolder(a.apply(.move(id, peer: dog, to: 0)))
    try checkSubfolder(a.folders[0].members == [dog, frog, cat])
    try checkSubfolder(!a.apply(.move(id, peer: dog, to: 3)))
    try checkSubfolder(!a.apply(.move(id, peer: dog, to: -1)))
    try checkSubfolder(!a.apply(.rename(id, "   ")))
    try checkSubfolder(a.apply(.rename(id, String(repeating: "🎈", count: 35))))
    try checkSubfolder(a.folders[0].title.count == 24)
    try checkSubfolder(a.apply(.rename(id, "  Друзья  ")))
    try checkSubfolder(a.folders[0].title == "Друзья")
    let saved = try JSONEncoder().encode(a)
    let restored = try JSONDecoder().decode(ChatSubfolderState.self, from: saved)
    try checkSubfolder(restored.valid && restored == a && b.folders.isEmpty)
    let full = a.placements([cat: 7, frog: 2, dog: 5, 66: 3])
    try checkSubfolder(full.count == 1 && full[0].anchor == 7 && full[0].hidden == [5, 2])
    let partial = a.placements([dog: 1])
    try checkSubfolder(partial.count == 1 && partial[0].hidden.isEmpty)
    try checkSubfolder(a.placements([:]).isEmpty && a == restored)
    try checkSubfolder(b.apply(.create(source: dog, target: cat, title: "Work")))
    try checkSubfolder(a.apply(.remove(id, peer: cat)))
    try checkSubfolder(a.folders[0].members == [dog, frog])
    try checkSubfolder(a.apply(.remove(id, peer: dog)))
    try checkSubfolder(a.folders.isEmpty && !a.apply(.add(cat, to: id)))
    let other = b.folders[0].id
    try checkSubfolder(b.apply(.ungroup(other)))
    try checkSubfolder(b.folders.isEmpty)
    try checkSubfolder(a.drop(source: dog, hovered: .folder(id), released: .folder(id), title: "") == nil)
    try checkSubfolder(a.apply(.create(source: 1, target: 2, title: "A")))
    try checkSubfolder(a.apply(.create(source: 3, target: 4, title: "B")))
    let placements = a.placements([1: 0, 2: 3, 3: 2, 4: 1])
    try checkSubfolder(placements.map { $0.anchor } == [3, 2])
    try checkSubfolder(placements.flatMap { $0.hidden } == [0, 1])
    let before = a
    try checkSubfolder(!a.apply(.move(a.folders[0].id, peer: 4, to: 1)))
    try checkSubfolder(!a.apply(.remove(a.folders[1].id, peer: 1)))
    try checkSubfolder(a == before && a.valid)
    let invalid = Data(#"{"folders":[{"id":"B3BD6F07-2A7D-41BF-87BC-91CF82BBD29E","title":"A","members":[1,1]}]}"#.utf8)
    let duplicate = try JSONDecoder().decode(ChatSubfolderState.self, from: invalid)
    try checkSubfolder(!duplicate.valid)
}
