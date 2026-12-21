import Foundation

protocol AlbumCatalog {
    var albums: [Album] { get }
    func album(id: String) -> Album?
    func resource(named: String) -> URL?
}

struct DemoCatalog: AlbumCatalog {
    let albums: [Album]
    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
        if let url = bundle.url(forResource: "catalog", withExtension: "json", subdirectory: "Demo"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([Album].self, from: data) {
            albums = decoded
        } else {
            albums = []
        }
    }

    func album(id: String) -> Album? { albums.first { $0.id == id } }

    func resource(named: String) -> URL? {
        bundle.url(forResource: named, withExtension: nil, subdirectory: "Demo")
    }
}
