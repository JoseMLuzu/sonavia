import Foundation
import Network

let wingmanService = "_wingman._tcp"

func localNetworkDenied(_ error: NWError) -> Bool {
    switch error {
    case .dns(let code): return code == -65570 // kDNSServiceErr_PolicyDenied
    case .posix(let code): return code == .EACCES || code == .EPERM
    default: return false
    }
}

let permissionMessage = "Allow Local Network access for Wingman in Settings → Privacy & Security → Local Network, then return to the app."

/// TCP is a byte stream. Each JSON packet has a bounded, four-byte length prefix.
final class FramedConnection {
    private let connection: NWConnection
    private let maximumPacket = 64 * 1024
    private var closed = false
    var onReady: (() -> Void)?
    var onPacket: ((WirePacket) -> Void)?
    var onClose: ((NWError?) -> Void)?

    init(_ connection: NWConnection) { self.connection = connection }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                self.onReady?()
                self.receiveHeader()
            case .waiting(let error), .failed(let error): self.close(error)
            case .cancelled: self.close()
            default: break
            }
        }
        connection.start(queue: .main)
    }

    func send(_ packet: WirePacket) {
        guard !closed else { return }
        do {
            let body = try JSONEncoder().encode(packet)
            guard body.count <= maximumPacket else { close(); return }
            var length = UInt32(body.count).bigEndian
            let header = withUnsafeBytes(of: &length) { Data($0) }
            connection.send(content: header + body, completion: .contentProcessed { [weak self] error in
                if let error = error { self?.close(error) }
            })
        } catch { close() }
    }

    private func receiveHeader() {
        guard !closed else { return }
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] data, _, _, error in
            guard let self = self, !self.closed else { return }
            guard error == nil, let data = data, data.count == 4 else { self.close(error); return }
            let size = data.reduce(0) { ($0 << 8) | Int($1) }
            guard size > 0, size <= self.maximumPacket else { self.close(); return }
            self.connection.receive(minimumIncompleteLength: size, maximumLength: size) { [weak self] body, _, _, error in
                guard let self = self, !self.closed else { return }
                guard error == nil, let body = body, body.count == size,
                      let packet = try? JSONDecoder().decode(WirePacket.self, from: body) else {
                    self.close(error)
                    return
                }
                self.onPacket?(packet)
                self.receiveHeader()
            }
        }
    }

    func close(_ error: NWError? = nil) {
        guard !closed else { return }
        closed = true
        connection.stateUpdateHandler = nil
        connection.cancel()
        onClose?(error)
    }

    deinit { connection.cancel() }
}
