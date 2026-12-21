import Foundation

struct Track: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let audioFile: String
    let duration: TimeInterval
}

struct Album: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let year: String
    let genre: String
    var addedOn: String? = nil
    let artwork: String
    let tracks: [Track]

    var duration: TimeInterval { tracks.reduce(0) { $0 + $1.duration } }
}

func timeLabel(_ seconds: TimeInterval) -> String {
    let value = Int(max(0, seconds.isFinite ? seconds : 0))
    return String(format: "%d:%02d", value / 60, value % 60)
}
