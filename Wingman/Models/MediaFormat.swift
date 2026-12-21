import Foundation
import SwiftUI

enum MediaFormat: String, Codable, CaseIterable, Identifiable {
    case vinyl, cassette, cd
    var id: Self { self }

    var title: String {
        switch self {
        case .vinyl: return "Vinyl"
        case .cassette: return "Cassette"
        case .cd: return "CD"
        }
    }

    var playerTitle: String {
        switch self {
        case .vinyl: return "Turntable"
        case .cassette: return "Tape deck"
        case .cd: return "CD player"
        }
    }

    var objectRatio: CGFloat { self == .cassette ? 1.56 : 1 }
}

final class FormatSelectionStore: ObservableObject {
    @Published private(set) var selected: MediaFormat?
    var active: MediaFormat { selected ?? .vinyl }
    var onSelection: ((MediaFormat) -> Void)?

    private let defaults: UserDefaults
    private let key = "sonavia.mediaFormat.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selected = defaults.string(forKey: key).flatMap(MediaFormat.init(rawValue:))
    }

    func select(_ format: MediaFormat, notify: Bool = true) {
        guard selected != format else { return }
        selected = format
        defaults.set(format.rawValue, forKey: key)
        if notify { onSelection?(format) }
    }
}
