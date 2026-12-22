import Foundation
import Network
import SwiftUI
import UIKit

struct PairingRequest: Identifiable {
    let id = UUID()
    let name: String
    let code: String
}

final class TurntableHost: ObservableObject {
    @Published private(set) var playback = PlaybackState()
    @Published private(set) var status = "Starting turntable…"
    @Published private(set) var connected = false
    @Published private(set) var pairing: PairingRequest?
    @Published private(set) var permissionDenied = false
    @Published private(set) var rememberedController = false

    private let formats: FormatSelectionStore
    private var requestedFormat: MediaFormat?
    var playbackCue: PlaybackCue { player.cue }
    private let player: RecordPlayer
    private let defaults: UserDefaults
    private var identity: InstallationIdentity?
    private var listener: NWListener?
    private var permissionProbe: NWBrowser?
    private var nextListenAttempt = Date.distantPast
    private var peer: FramedConnection?
    private var security: SessionSecurity?
    private var commitment: Data?
    private var peerHello: SessionHello?
    private var lastMessage = Date()
    private var heartbeat: Timer?
    private var approved = false
    private var awaitingApproval = false

    private let pinKey = "approvedControllerKey"

    init(player: RecordPlayer, formats: FormatSelectionStore, defaults: UserDefaults = .standard) {
        self.formats = formats
        self.player = player
        self.defaults = defaults
        rememberedController = defaults.data(forKey: pinKey) != nil
        playback = player.state
        player.onState = { [weak self] state in
            self?.playback = state
            self?.publishState()
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
        formats.onSelection = { [weak self] format in
            guard let self = self, self.approved, self.requestedFormat != nil else { return }
            self.send(.formatState(format, requestID: nil))
        }
    }

    deinit {
        heartbeat?.invalidate()
        listener?.cancel()
        permissionProbe?.cancel()
        peer?.close()
    }

    func start() {
        if permissionDenied {
            listener?.cancel()
            listener = nil
        }
        guard listener == nil else { return }
        permissionDenied = false
        do {
            let identity = try InstallationIdentity()
            self.identity = identity
            nextListenAttempt = Date().addingTimeInterval(3)
            let listener = try NWListener(using: .tcp)
            self.listener = listener
            let name = String(UIDevice.current.name.prefix(12))
            listener.service = NWListener.Service(name: "Wingman · \(name) · \(identity.suffix)", type: wingmanService)
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                guard let self = self, self.listener === listener else { return }
                switch state {
                case .ready:
                    if self.peer == nil { self.status = "Ready for iPhone" }
                case .waiting(let error):
                    if localNetworkDenied(error) { self.networkDenied() }
                    else if self.peer == nil { self.status = "Waiting for local network…" }
                case .failed(let error):
                    if localNetworkDenied(error) { self.networkDenied() }
                    else {
                        self.status = "Network unavailable · retrying"
                        self.listener = nil
                        self.nextListenAttempt = Date().addingTimeInterval(3)
                    }
                default: break
                }
            }
            listener.start(queue: .main)
            checkLocalNetworkPermission()
        } catch {
            status = "Turntable setup failed. Tap Retry."
        }
    }

    // Browsing provides the Bonjour policy-denied error even if a listener
    // is ready to accept TCP connections but cannot advertise its service.
    private func checkLocalNetworkPermission() {
        permissionProbe?.cancel()
        let probe = NWBrowser(for: .bonjour(type: wingmanService, domain: "local."), using: .tcp)
        permissionProbe = probe
        probe.stateUpdateHandler = { [weak self, weak probe] state in
            guard let self = self, self.permissionProbe === probe else { return }
            switch state {
            case .waiting(let error), .failed(let error):
                if localNetworkDenied(error) { self.networkDenied() }
            default: break
            }
        }
        probe.browseResultsChangedHandler = { [weak self, weak probe] results, _ in
            guard let self = self, self.permissionProbe === probe, !results.isEmpty else { return }
            probe?.cancel()
            self.permissionProbe = nil
        }
        probe.start(queue: .main)
    }

    private func networkDenied() {
        permissionDenied = true
        peer?.close()
        status = "Local Network access required"
        listener?.cancel()
        listener = nil
        permissionProbe?.cancel()
        permissionProbe = nil
    }

    private func accept(_ connection: NWConnection) {
        guard !permissionDenied, peer == nil, let identity = identity else { connection.cancel(); return }
        let peer = FramedConnection(connection)
        self.peer = peer
        security = SessionSecurity(identity: identity, name: UIDevice.current.name, controller: false)
        lastMessage = Date()
        status = "Connecting…"
        peer.onPacket = { [weak self, weak peer] packet in
            guard let self = self, self.peer === peer else { return }
            do { try self.receive(packet) } catch { self.peer?.close() }
        }
        peer.onClose = { [weak self, weak peer] error in
            guard let self = self, self.peer === peer else { return }
            self.resetPeer()
            if let error = error, localNetworkDenied(error) {
                self.networkDenied()
            }
        }
        peer.start()
    }

    private func receive(_ packet: WirePacket) throws {
        guard let security = security else { throw ConnectionFailure.invalidMessage }
        switch packet {
        case .commitment(let value):
            guard commitment == nil, value.count == 32 else { throw ConnectionFailure.invalidMessage }
            commitment = value
            peer?.send(.hello(security.hello))
        case .hello(let hello):
            guard peerHello == nil, commitment == hello.commitment else { throw ConnectionFailure.invalidMessage }
            try security.establish(with: hello)
            peerHello = hello
        case .encrypted(let sequence, let box):
            let message = try security.open(sequence: sequence, box: box)
            switch message {
            case .ready(let needsConfirmation, let format):
                guard !approved, !awaitingApproval, let hello = peerHello, let code = security.code else {
                    throw ConnectionFailure.invalidMessage
                }
                requestedFormat = format
                if !needsConfirmation, defaults.data(forKey: pinKey) == hello.identity {
                    approvePeer()
                } else {
                    awaitingApproval = true
                    pairing = PairingRequest(name: hello.name, code: code)
                    status = "Pairing requested"
                }
            case .ping:
                break
            case .setFormat(let format, let requestID):
                guard approved, requestedFormat != nil else { throw ConnectionFailure.untrustedPeer }
                formats.select(format, notify: false)
                send(.formatState(formats.active, requestID: requestID))
            case .command(let command):
                guard approved else { throw ConnectionFailure.untrustedPeer }
                player.handle(command)
                publishState()
            default: throw ConnectionFailure.invalidMessage
            }
        }
        lastMessage = Date()
    }

    func approve(_ request: PairingRequest) {
        guard awaitingApproval, pairing?.id == request.id else { return }
        approvePeer()
    }

    private func approvePeer() {
        guard let hello = peerHello, security?.code != nil else { return }
        defaults.set(hello.identity, forKey: pinKey)
        rememberedController = true
        awaitingApproval = false
        pairing = nil
        approved = true
        connected = true
        status = "Connected · \(hello.name)"
        if let requestedFormat = requestedFormat {
            formats.select(requestedFormat, notify: false)
        }
        send(.approved(player.state, format: requestedFormat == nil ? nil : formats.active))
    }

    func deny(_ request: PairingRequest) {
        guard awaitingApproval, pairing?.id == request.id else { return }
        pairing = nil
        awaitingApproval = false
        send(.denied)
        status = "Pairing declined"
        // Allow the encrypted denial to reach the controller before closing.
        let rejected = peer
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { rejected?.close() }
    }

    func forgetController() {
        defaults.removeObject(forKey: pinKey)
        rememberedController = false
        peer?.close()
    }

    func handle(_ command: PlaybackCommand) { player.handle(command) }

    private func send(_ message: SecureMessage) {
        guard let security = security else { return }
        do { peer?.send(try security.seal(message)) }
        catch { peer?.close() }
    }

    private func publishState() {
        if approved { send(.state(player.state)) }
    }

    private func tick() {
        if listener == nil, !permissionDenied, identity != nil, Date() >= nextListenAttempt { start() }
        guard peer != nil else { return }
        if Date().timeIntervalSince(lastMessage) > (awaitingApproval ? 65 : 8) {
            peer?.close()
        } else if approved {
            publishState()
        }
    }

    private func resetPeer() {
        peer = nil
        security = nil
        commitment = nil
        peerHello = nil
        requestedFormat = nil
        pairing = nil
        approved = false
        awaitingApproval = false
        connected = false
        if permissionDenied { status = "Local Network access required" }
        else if listener == nil { status = "Waiting for local network…" }
        else { status = "Ready for iPhone" }
    }
}
