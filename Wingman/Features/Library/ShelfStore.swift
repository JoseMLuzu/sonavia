import SwiftUI

/// The shelf is personal to this installation. Records and the remembered position
/// are identified by catalog ID so an updated catalog can be reconciled safely.
final class ShelfStore: ObservableObject {
    @Published private(set) var albums: [Album]
    @Published private(set) var focusedID: String?

    @Published private(set) var hidden: Set<String>
    @Published private(set) var history: [String]
    var display: [Album] { albums.filter { !hidden.contains($0.id) } }
    var recent: [Album] { history.compactMap { id in albums.first { $0.id == id } } }

    func togglePin(_ id: String) {
        if hidden.contains(id) { hidden.remove(id) } else { hidden.insert(id) }
        save()
    }

    func recordPlayback(_ id: String) {
        guard history.first != id, albums.contains(where: { $0.id == id }) else { return }
        history = [id] + history.filter { $0 != id }
        save()
    }

    func moveDisplay(fromOffsets source: IndexSet, toOffset destination: Int) {
        var pinned = display
        pinned.move(fromOffsets: source, toOffset: destination)
        var iterator = pinned.makeIterator()
        albums = albums.map { hidden.contains($0.id) ? $0 : iterator.next()! }
        save()
    }

    private struct Preference: Codable {
        var order: [String]
        var lastRecord: String?
        var hidden: Set<String>?
        var history: [String]?
    }

    private let defaults: UserDefaults
    private let storageKey = "wingman.personalShelf.v1"

    init(albums catalogAlbums: [Album], defaults: UserDefaults = .standard, initialDisplayCount: Int = 3) {
        self.defaults = defaults

        let saved = defaults.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode(Preference.self, from: $0) }
        let catalog = Dictionary(catalogAlbums.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var added = Set<String>()
        let order = (saved?.order ?? []) + catalogAlbums.map(\.id)
        let reconciled = order.compactMap { id -> Album? in
            guard let album = catalog[id], added.insert(id).inserted else { return nil }
            return album
        }

        albums = reconciled
        hidden = saved?.hidden ?? Set(reconciled.dropFirst(max(initialDisplayCount, saved?.order.count ?? 0)).map(\.id))
        history = saved?.history ?? []
        if let last = saved?.lastRecord, added.contains(last) {
            focusedID = last
        } else {
            focusedID = reconciled.first?.id
        }
        if !reconciled.isEmpty { save() }
    }

    var focusedAlbum: Album? { albums.first { $0.id == focusedID } }

    func focus(_ id: String) {
        guard id != focusedID, albums.contains(where: { $0.id == id }) else { return }
        focusedID = id
        save()
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        albums.move(fromOffsets: source, toOffset: destination)
        save()
    }

    private func save() {
        let preference = Preference(order: albums.map(\.id), lastRecord: focusedID, hidden: hidden, history: history)
        if let data = try? JSONEncoder().encode(preference) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
