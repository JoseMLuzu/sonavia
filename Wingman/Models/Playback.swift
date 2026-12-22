import Foundation

enum PlaybackPhase: String, Codable {
    case idle, loading, playing, paused, finished
}

enum PlaybackRepeat: String, Codable, CaseIterable {
    case off, album, track

    var nextMode: Self {
        switch self {
        case .off: return .album
        case .album: return .track
        case .track: return .off
        }
    }

    var label: String {
        switch self {
        case .off: return "Off"
        case .album: return "Album"
        case .track: return "Track"
        }
    }
}

struct PlaybackState: Codable, Equatable {
    var albumID: String?
    var trackID: String?
    var phase: PlaybackPhase = .idle
    var elapsed: TimeInterval = 0
    var duration: TimeInterval = 0
    var error: String?
    // Optional values let older controllers and receivers retain their existing wire format.
    var shuffleEnabled: Bool?
    var repeatMode: PlaybackRepeat?
}

enum PlaybackCommand: Codable, Equatable {
    case playAlbum(String)
    case playTrack(album: String, track: String)
    case play
    case pause
    case previous
    case seek(TimeInterval)
    case next
    case eject
    case setShuffle(Bool)
    case setRepeat(PlaybackRepeat)
}


/// The indices belong to a single album. Changing the order preserves the current song.
struct AlbumQueue {
    private(set) var order: [Int] = []
    private(set) var position = 0

    var current: Int? { order.indices.contains(position) ? order[position] : nil }

    mutating func configure(count: Int, startingAt: Int? = nil, shuffled: Bool) {
        order = Array(0..<count)
        position = 0
        if shuffled {
            order.shuffle()
            if let startingAt = startingAt, let index = order.firstIndex(of: startingAt) {
                order.swapAt(0, index)
            }
        } else if let startingAt = startingAt, order.indices.contains(startingAt) {
            position = startingAt
        }
    }

    mutating func advance(repeatsAlbum: Bool) -> Int? {
        guard !order.isEmpty else { return nil }
        if position + 1 < order.count {
            position += 1
        } else if repeatsAlbum {
            position = 0
        } else { return nil }
        return current
    }

    mutating func previous() -> Int? {
        position = max(0, position - 1)
        return current
    }

    mutating func restart() -> Int? {
        position = 0
        return current
    }
}
