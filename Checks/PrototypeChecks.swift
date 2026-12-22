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
        try checkFormats()
        try checkQueue()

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
                                  elapsed: 3, duration: 16, shuffleEnabled: true, repeatMode: .track)
        guard case .encrypted(let replySequence, let replyBox) = try turntable.seal(.approved(state)),
              case .approved(let decoded, _) = try controller.open(sequence: replySequence, box: replyBox) else {
            throw CheckError.failure("Invalid state reply")
        }
        try require(decoded == state, "Playback state changed in transit")

        let requestID = UUID()
        guard case .encrypted(let formatSequence, let formatBox) = try controller.seal(.setFormat(.cassette, requestID: requestID)),
              case .setFormat(let format, let receivedID) = try turntable.open(sequence: formatSequence, box: formatBox) else {
            throw CheckError.failure("Invalid format request")
        }
        try require(format == .cassette && receivedID == requestID, "Format request changed in transit")
        guard case .encrypted(let ackSequence, let ackBox) = try turntable.seal(.formatState(.cassette, requestID: requestID)),
              case .formatState(let confirmed, let confirmedID) = try controller.open(sequence: ackSequence, box: ackBox) else {
            throw CheckError.failure("Invalid format confirmation")
        }
        try require(confirmed == .cassette && confirmedID == requestID, "Format confirmation changed in transit")

        guard case .encrypted(let shuffleSequence, let shuffleBox) = try controller.seal(.command(.setShuffle(true))),
              case .command(.setShuffle(true)) = try turntable.open(sequence: shuffleSequence, box: shuffleBox) else {
            throw CheckError.failure("Invalid shuffle command")
        }
        guard case .encrypted(let repeatSequence, let repeatBox) = try controller.seal(.command(.setRepeat(.track))),
              case .command(.setRepeat(.track)) = try turntable.open(sequence: repeatSequence, box: repeatBox) else {
            throw CheckError.failure("Invalid repeat command")
        }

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
        print("PASS: album shuffle and repeat order, catalog and audio resources, shelf order and focus persistence, catalog reconciliation, matching session codes, authenticated commands and state, tamper/replay rejection, fresh reconnect keys, format persistence and encrypted format synchronization.")
    }

    private static func checkQueue() throws {
        var queue = AlbumQueue()
        queue.configure(count: 3, startingAt: 1, shuffled: false)
        try require(queue.current == 1, "Direct track selection changed")
        try require(queue.advance(repeatsAlbum: false) == 2, "Next track out of order")
        try require(queue.advance(repeatsAlbum: false) == nil, "Album failed to end")
        try require(queue.advance(repeatsAlbum: true) == 0, "Repeat album failed to wrap")
        queue.configure(count: 5, startingAt: 3, shuffled: true)
        try require(queue.current == 3, "Shuffle interrupted the current track")
        try require(Set(queue.order) == Set(0..<5), "Shuffle lost or duplicated tracks")
        let second = queue.advance(repeatsAlbum: false)
        try require(second != nil && second != 3, "Shuffled queue did not advance")
        try require(queue.previous() == 3, "Previous track did not follow shuffled order")
        queue.configure(count: 0, shuffled: true)
        try require(queue.current == nil && queue.advance(repeatsAlbum: true) == nil, "Empty queue advanced")
    }

    private enum LegacyMessage: Codable {
        case ready(needsConfirmation: Bool)
        case approved(PlaybackState)
    }

    private static func checkFormats() throws {
        let suite = "SonaviaFormatCheck.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            throw CheckError.failure("Could not create format test preferences")
        }
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FormatSelectionStore(defaults: defaults)
        try require(store.selected == nil && store.active == .vinyl, "First use should show the picker")
        store.select(.cassette)
        try require(FormatSelectionStore(defaults: defaults).selected == .cassette, "Format choice was not persisted")
        store.select(.cd, notify: false)
        try require(FormatSelectionStore(defaults: defaults).selected == .cd, "Remote choice was not persisted")

        // Old peers ignore optional capability fields and keep their existing playback flow.
        let legacyReady = try JSONEncoder().encode(LegacyMessage.ready(needsConfirmation: true))
        guard case .ready(true, nil) = try JSONDecoder().decode(SecureMessage.self, from: legacyReady) else {
            throw CheckError.failure("Legacy ready message is incompatible")
        }
        let newerReady = try JSONEncoder().encode(SecureMessage.ready(needsConfirmation: true, format: .cd))
        guard case .ready(true) = try JSONDecoder().decode(LegacyMessage.self, from: newerReady) else {
            throw CheckError.failure("New ready message is incompatible with legacy peers")
        }
        let state = PlaybackState()
        let legacyApproval = try JSONEncoder().encode(LegacyMessage.approved(state))
        guard case .approved(let oldState, nil) = try JSONDecoder().decode(SecureMessage.self, from: legacyApproval) else {
            throw CheckError.failure("Legacy approval is incompatible")
        }
        try require(oldState == state, "Legacy approval state changed")
        let newApproval = try JSONEncoder().encode(SecureMessage.approved(state, format: .vinyl))
        guard case .approved(let decoded) = try JSONDecoder().decode(LegacyMessage.self, from: newApproval) else {
            throw CheckError.failure("New approval is incompatible with legacy peers")
        }
        try require(decoded == state, "New approval state changed")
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
