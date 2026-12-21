import Foundation

enum PlaybackPhase: String, Codable {
    case idle, loading, playing, paused, finished
}

struct PlaybackState: Codable, Equatable {
    var albumID: String?
    var trackID: String?
    var phase: PlaybackPhase = .idle
    var elapsed: TimeInterval = 0
    var duration: TimeInterval = 0
    var error: String?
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
}
