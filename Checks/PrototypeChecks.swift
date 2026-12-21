import Foundation
import CryptoKit
import AVFoundation

enum CheckError: Error {
    case failure(String)
}

func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw CheckError.failure(message) }
}

@main
enum PrototypeChecks {
    static func main() throws {
        guard CommandLine.arguments.count == 2,
              let bundle = Bundle(path: CommandLine.arguments[1]) else {
            throw CheckError.failure("Pass the path to the built Wingman.app.")
        }
        let catalog = DemoCatalog(bundle: bundle)
        try require(catalog.albums.count == 12, "Expected twelve demo albums")
        var trackCount = 0
        for album in catalog.albums {
            try require(catalog.resource(named: album.artwork) != nil, "Missing artwork for \(album.id)")
            try require(catalog.album(id: album.id) == album, "Album lookup failed")
            for track in album.tracks {
                guard let url = catalog.resource(named: track.audioFile) else {
                    throw CheckError.failure("Missing audio for \(track.id)")
                }
                let file = try AVAudioFile(forReading: url)
                let frames = AVAudioFrameCount(file.length)
                guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else {
                    throw CheckError.failure("Could not allocate audio buffer")
                }
                try file.read(into: buffer)
                let duration = Double(buffer.frameLength) / file.processingFormat.sampleRate
                try require(abs(duration - track.duration) < 0.01, "Incorrect audio duration")
                trackCount += 1
            }
        }
        try require(trackCount == 15, "Expected fifteen tracks")
        try checkShelf(Array(catalog.albums.prefix(3)))

        // Exercise the actual key agreement and encrypted Codable messages without
        // requiring simulator, Bonjour, audio output, or a device Keychain.
        let phone = InstallationIdentity(key: P256.KeyAgreement.PrivateKey())
        let pad = InstallationIdentity(key: P256.KeyAgreement.PrivateKey())
        let controller = SessionSecurity(identity: phone, name: "iPhone", controller: true)
        let turntable = SessionSecurity(identity: pad, name: "iPad", controller: false)
        let commitment = controller.hello.commitment
        try controller.establish(with: turntable.hello)
        try require(controller.hello.commitment == commitment, "Commitment changed")
        try turntable.establish(with: controller.hello)
        try require(controller.code == turntable.code && controller.code?.count == 6, "Codes differ")

        let packet = try controller.seal(.command(.playAlbum("afterglow")))
        let bytes = try JSONEncoder().encode(packet)
        guard case .encrypted(let sequence, let box) = try JSONDecoder().decode(WirePacket.self, from: bytes) else {
            throw CheckError.failure("Invalid encrypted packet")
        }
        var tampered = box
        tampered[tampered.startIndex] ^= 1
        do {
            _ = try turntable.open(sequence: sequence, box: tampered)
            throw CheckError.failure("Tampering was accepted")
        } catch is CheckError { throw CheckError.failure("Tampering was accepted") }
        catch {}
        guard case .command(let command) = try turntable.open(sequence: sequence, box: box) else {
            throw CheckError.failure("Invalid command")
        }
        try require(command == .playAlbum("afterglow"), "Command changed in transit")
        do {
            _ = try turntable.open(sequence: sequence, box: box)
            throw CheckError.failure("Replay was accepted")
        } catch is CheckError { throw CheckError.failure("Replay was accepted") }
        catch {}

        let state = PlaybackState(albumID: "afterglow", trackID: "afterglow-1", phase: .playing,
                                  elapsed: 3, duration: 16)
        guard case .encrypted(let replySequence, let replyBox) = try turntable.seal(.approved(state)),
              case .approved(let decoded) = try controller.open(sequence: replySequence, box: replyBox) else {
            throw CheckError.failure("Invalid state reply")
        }
        try require(decoded == state, "Playback state changed in transit")

        let reconnectPhone = SessionSecurity(identity: phone, name: "iPhone", controller: true)
        let reconnectPad = SessionSecurity(identity: pad, name: "iPad", controller: false)
        try reconnectPhone.establish(with: reconnectPad.hello)
        try reconnectPad.establish(with: reconnectPhone.hello)
        try require(reconnectPhone.code == reconnectPad.code, "Reconnect codes differ")
        do {
            _ = try reconnectPad.open(sequence: sequence, box: box)
            throw CheckError.failure("An old session packet was accepted")
        } catch is CheckError { throw CheckError.failure("An old session packet was accepted") }
        catch {}
        print("PASS: catalog and audio resources, shelf order and focus persistence, catalog reconciliation, matching session codes, authenticated commands and state, tamper/replay rejection, fresh reconnect keys.")
    }

    private static func checkShelf(_ albums: [Album]) throws {
        let suite = "WingmanShelfCheck.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            throw CheckError.failure("Could not create shelf test preferences")
        }
        defer { defaults.removePersistentDomain(forName: suite) }
        let shelf = ShelfStore(albums: albums, defaults: defaults)
        try require(shelf.albums.map(\.id) == albums.map(\.id), "New shelf should use catalog order")
        shelf.focus(albums[1].id)
        shelf.move(fromOffsets: IndexSet(integer: 1), toOffset: 3)
        let expected = [albums[0].id, albums[2].id, albums[1].id]
        let restored = ShelfStore(albums: albums, defaults: defaults)
        try require(restored.albums.map(\.id) == expected, "Personal shelf order did not persist")
        try require(restored.focusedID == albums[1].id, "Moved record lost its remembered position")

        let reduced = ShelfStore(albums: [albums[0], albums[2]], defaults: defaults)
        try require(reduced.albums.map(\.id) == Array(expected.prefix(2)), "Removed records should be reconciled")
        try require(reduced.focusedID == albums[0].id, "Missing remembered record should fall back safely")
        let expanded = ShelfStore(albums: albums, defaults: defaults)
        try require(expanded.albums.map(\.id) == expected, "New records should be appended to the personal shelf")
        expanded.togglePin(albums[2].id)
        expanded.recordPlayback(albums[1].id)
        expanded.moveDisplay(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        let pinned = ShelfStore(albums: albums, defaults: defaults)
        try require(pinned.display.map(\.id) == [albums[1].id, albums[0].id], "Pin order lost")
        try require(pinned.recent.first?.id == albums[1].id, "Playback history lost")


    }

}
