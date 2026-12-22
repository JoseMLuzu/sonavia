import Foundation
import Network
import SwiftUI
import UIKit

struct DiscoveredTurntable: Identifiable, Equatable {
    let id: String
    let name: String
    let endpoint: NWEndpoint
}

enum ControllerPhase: Equatable {
    case searching, connecting, pairing, connected, disconnected
}

struct AlbumSendEvent: Equatable {
    let albumID: String
    let id = UUID()
}

final class LibraryController: ObservableObject {
    @Published private(set) var turntables: [DiscoveredTurntable] = []
    @Published private(set) var selectedID: String?
    @Published private var remotePlayback = PlaybackState()
    @Published private var localPlayback = PlaybackState()

    var isLocal: Bool { selectedID == nil }
    var canControlPlayback: Bool { isLocal || phase == .connected }
    var playback: PlaybackState { isLocal ? localPlayback : remotePlayback }
    var playbackIssue: String? { isLocal ? localPlayback.error : issue ?? (phase == .connected ? remotePlayback.error : nil) }
    @Published private(set) var phase: ControllerPhase = .searching
    @Published private(set) var pairingCode: String?
    @Published private(set) var needsCodeConfirmation = false
    @Published private(set) var permissionDenied = false
    @Published private(set) var issue: String?
    @Published private(set) var albumSendEvent: AlbumSendEvent?

    @Published private(set) var confirmedFormat: MediaFormat?
    private var pendingFormatRequest: UUID?
    private var waitingFormat: MediaFormat?
    private let formats: FormatSelectionStore

    var playbackCue: PlaybackCue { localPlayer.cue }
    private let localPlayer: RecordPlayer
    private let defaults: UserDefaults
    private var browser: NWBrowser?
    private var peer: FramedConnection?
    private var identity: InstallationIdentity?
    private var security: SessionSecurity?
    private var serverHello: SessionHello?
    private var selected: DiscoveredTurntable?
    private var queuedAlbum: (id: String, track: String?)?
    private var lastMessage = Date()
    private var lastPing = Date()
    private var nextAttempt = Date.distantPast
    private var nextBrowseAttempt = Date.distantPast
    private var waitingApproval: PlaybackState?
    private var timer: Timer?
    private var rejected = false
    private let selectionKey = "selectedTurntable"
    private let pinsKey = "turntablePublicKeys"

    init(player: RecordPlayer, formats: FormatSelectionStore, defaults: UserDefaults = .standard) {
        self.formats = formats
        localPlayer = player
        self.defaults = defaults
        selectedID = defaults.string(forKey: selectionKey)
        localPlayback = player.state
        player.onState = { [weak self] state in self?.localPlayback = state }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        formats.onSelection = { [weak self] format in self?.requestFormat(format) }
    }

    deinit {
        timer?.invalidate()
        browser?.cancel()
        peer?.close()
    }

    var selectedName: String? { selected?.name ?? selectedID }

    func start() {
        if peer != nil, phase == .connected, Date().timeIntervalSince(lastMessage) > 8 {
            peer?.close()
        }
        if permissionDenied {
            browser?.cancel()
            browser = nil
        }
        guard browser == nil else { reconnectIfPossible(); return }
        permissionDenied = false
        issue = nil
        do {
            identity = try InstallationIdentity()
        } catch {
            issue = "Could not access the secure installation key. Tap Retry."
            return
        }
        let browser = NWBrowser(for: .bonjour(type: wingmanService, domain: "local."), using: .tcp)
        self.browser = browser
        nextBrowseAttempt = Date().addingTimeInterval(3)
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            guard let self = self, self.browser === browser else { return }
            switch state {
            case .ready:
                self.permissionDenied = false
                if !self.rejected { self.issue = nil }
            case .waiting(let error):
                self.permissionDenied = localNetworkDenied(error)
                self.issue = self.permissionDenied ? permissionMessage : "Waiting for the local network…"
                self.turntables = []
                if self.permissionDenied {
                    self.browser?.cancel()
                    self.browser = nil
                }
            case .failed(let error):
                self.permissionDenied = localNetworkDenied(error)
                self.issue = self.permissionDenied ? permissionMessage : "Network search interrupted · retrying"
                self.browser = nil
                self.turntables = []
                self.nextBrowseAttempt = Date().addingTimeInterval(3)
            default: break
            }
        }
        browser.browseResultsChangedHandler = { [weak self, weak browser] results, _ in
            guard let self = self, self.browser === browser else { return }
            let devices: [DiscoveredTurntable] = results.compactMap { result in
                guard case .service(let name, _, _, _) = result.endpoint else { return nil }
                return DiscoveredTurntable(id: name, name: name, endpoint: result.endpoint)
            }
            self.turntables = Dictionary(devices.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                .values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            self.reconnectIfPossible()
        }
        browser.start(queue: .main)
    }

    func select(_ turntable: DiscoveredTurntable) {
        if isLocal { localPlayer.handle(.pause) }
        if selectedID != turntable.id {
            disconnectPeer()
            remotePlayback = PlaybackState()
            queuedAlbum = nil
        }
        selected = turntable
        selectedID = turntable.id
        defaults.set(turntable.id, forKey: selectionKey)
        rejected = false
        issue = nil
        nextAttempt = .distantPast
        reconnectIfPossible()
    }

    func playAlbum(_ id: String, track: String? = nil) {
        if isLocal {
            localPlayer.handle(track.map { .playTrack(album: id, track: $0) } ?? .playAlbum(id))
            albumSendEvent = AlbumSendEvent(albumID: id)
            return
        }
        if phase == .connected {
            sendAlbum(id, track: track)
        } else {
            queuedAlbum = (id, track)
            rejected = false
            issue = nil
            nextAttempt = .distantPast
            reconnectIfPossible()
        }
    }

    func command(_ command: PlaybackCommand) {
        if isLocal { localPlayer.handle(command); return }
        guard phase == .connected else { return }
        if command == .eject && confirmedFormat == nil { return }
        if case .setShuffle = command, remotePlayback.shuffleEnabled == nil { return }
        if case .setRepeat = command, remotePlayback.repeatMode == nil { return }
        send(.command(command))
    }

    func disconnect() {
        disconnectPeer()
        selected = nil
        selectedID = nil
        defaults.removeObject(forKey: selectionKey)
        queuedAlbum = nil
        rejected = false
        issue = nil
        remotePlayback = PlaybackState()
        phase = .searching
    }

    func forgetSelectedPairing() {
        if let id = selectedID {
            var pins = defaults.dictionary(forKey: pinsKey) as? [String: Data] ?? [:]
            pins.removeValue(forKey: id)
            defaults.set(pins, forKey: pinsKey)
        }
        disconnect()
    }

    private func reconnectIfPossible() {
        guard peer == nil, !rejected, !permissionDenied, Date() >= nextAttempt,
              let id = selectedID, let identity = identity else { return }
        guard let found = turntables.first(where: { $0.id == id }) else {
            phase = .disconnected
            return
        }
        selected = found
        let peer = FramedConnection(NWConnection(to: found.endpoint, using: .tcp))
        self.peer = peer
        let security = SessionSecurity(identity: identity, name: UIDevice.current.name, controller: true)
        self.security = security
        serverHello = nil
        confirmedFormat = nil
        pendingFormatRequest = nil
        waitingFormat = nil
        pairingCode = nil
        needsCodeConfirmation = false
        waitingApproval = nil
        phase = .connecting
        issue = nil
        lastMessage = Date()
        lastPing = Date()
        peer.onReady = { [weak peer] in peer?.send(.commitment(security.hello.commitment)) }
        peer.onPacket = { [weak self, weak peer] packet in
            guard let self = self, self.peer === peer else { return }
            do { try self.receive(packet) }
            catch {
                self.issue = "Secure connection could not be verified."
                self.rejected = true
                peer?.close()
            }
        }
        peer.onClose = { [weak self, weak peer] error in
            guard let self = self, self.peer === peer else { return }
            self.resetPeer()
            if let error = error, localNetworkDenied(error) {
                self.permissionDenied = true
                self.issue = permissionMessage
            }
            self.nextAttempt = Date().addingTimeInterval(2)
        }
        peer.start()
    }

    private func receive(_ packet: WirePacket) throws {
        guard let security = security else { throw ConnectionFailure.invalidMessage }
        switch packet {
        case .hello(let hello):
            guard serverHello == nil, phase == .connecting else { throw ConnectionFailure.invalidMessage }
            let pins = defaults.dictionary(forKey: pinsKey) as? [String: Data] ?? [:]
            if let id = selectedID, let pinned = pins[id], pinned != hello.identity {
                throw ConnectionFailure.untrustedPeer
            }
            try security.establish(with: hello)
            serverHello = hello
            peer?.send(.hello(security.hello))
            pairingCode = security.code
            phase = .pairing
            needsCodeConfirmation = selectedID.flatMap { pins[$0] } == nil
            send(.ready(needsConfirmation: needsCodeConfirmation, format: formats.active))
        case .encrypted(let sequence, let box):
            switch try security.open(sequence: sequence, box: box) {
            case .approved(let state, let format):
                guard phase == .pairing, waitingApproval == nil, serverHello != nil else {
                    throw ConnectionFailure.invalidMessage
                }
                waitingApproval = state
                waitingFormat = format
                completePairingIfReady()
            case .state(let state):
                if phase == .pairing, waitingApproval != nil {
                    waitingApproval = state
                } else {
                    guard phase == .connected else { throw ConnectionFailure.invalidMessage }
                    remotePlayback = state
                }
            case .formatState(let format, let requestID):
                if phase == .pairing && waitingApproval != nil {
                    waitingFormat = format
                    break
                }
                guard phase == .connected else { throw ConnectionFailure.invalidMessage }
                confirmedFormat = format
                if let requestID = requestID {
                    if requestID == pendingFormatRequest { pendingFormatRequest = nil }
                } else if pendingFormatRequest == nil {
                    formats.select(format, notify: false)
                }
            case .denied:
                guard phase == .pairing else { throw ConnectionFailure.invalidMessage }
                issue = "Pairing was declined on the turntable. Select it to try again."
                rejected = true
                queuedAlbum = nil
                peer?.close()
            default: throw ConnectionFailure.invalidMessage
            }
        default: throw ConnectionFailure.invalidMessage
        }
        lastMessage = Date()
    }

    func confirmCode() {
        guard phase == .pairing, needsCodeConfirmation else { return }
        needsCodeConfirmation = false
        completePairingIfReady()
    }

    private func completePairingIfReady() {
        guard !needsCodeConfirmation, let state = waitingApproval,
              let hello = serverHello, let id = selectedID else { return }
        var pins = defaults.dictionary(forKey: pinsKey) as? [String: Data] ?? [:]
        pins[id] = hello.identity
        defaults.set(pins, forKey: pinsKey)
        waitingApproval = nil
        remotePlayback = state
        phase = .connected
        pairingCode = nil
        confirmedFormat = waitingFormat
        waitingFormat = nil
        if confirmedFormat != nil && confirmedFormat != formats.active {
            requestFormat(formats.active)
        }
        if let album = queuedAlbum {
            queuedAlbum = nil
            sendAlbum(album.id, track: album.track)
        }
    }

    private func requestFormat(_ format: MediaFormat) {
        guard phase == .connected, confirmedFormat != nil else { return }
        let request = UUID()
        pendingFormatRequest = request
        if !send(.setFormat(format, requestID: request)) { pendingFormatRequest = nil }
    }

    private func sendAlbum(_ id: String, track: String?) {
        // The UI cue is emitted only after the command has been handed to the
        // connection. Actual playback remains driven by the returned state.
        let command = track.map { PlaybackCommand.playTrack(album: id, track: $0) } ?? .playAlbum(id)
        if send(.command(command)) {
            albumSendEvent = AlbumSendEvent(albumID: id)
        }
    }

    @discardableResult
    private func send(_ message: SecureMessage) -> Bool {
        guard let security = security, let peer = peer else { return false }
        do {
            peer.send(try security.seal(message))
            return true
        } catch {
            peer.close()
            return false
        }
    }

    private func tick() {
        if browser == nil, !permissionDenied, identity != nil, Date() >= nextBrowseAttempt { start() }
        if peer == nil {
            reconnectIfPossible()
            return
        }
        let now = Date()
        let timeout: TimeInterval = phase == .pairing ? 65 : 8
        if now.timeIntervalSince(lastMessage) > timeout {
            peer?.close()
        } else if (phase == .connected || phase == .pairing), now.timeIntervalSince(lastPing) >= 2 {
            send(.ping)
            lastPing = now
        }
    }

    private func resetPeer() {
        peer = nil
        security = nil
        serverHello = nil
        confirmedFormat = nil
        pendingFormatRequest = nil
        waitingFormat = nil
        pairingCode = nil
        needsCodeConfirmation = false
        waitingApproval = nil
        phase = selectedID == nil ? .searching : .disconnected
    }

    private func disconnectPeer() {
        let previous = peer
        resetPeer()
        previous?.close()
    }
}
