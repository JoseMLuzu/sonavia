import Foundation
import CryptoKit
import Security

enum ConnectionFailure: Error {
    case invalidMessage, untrustedPeer, keychain(OSStatus)
}

/// A persistent installation key. Public peer keys are remembered after a user
/// compares the session code and approves the connection on the turntable.
struct InstallationIdentity {
    let key: P256.KeyAgreement.PrivateKey

    init(key: P256.KeyAgreement.PrivateKey) { self.key = key }

    init() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.wingman.prototype.identity",
            kSecAttrAccount as String: "agreement-key"
        ]
        var result: CFTypeRef?
        var read = query
        read[kSecReturnData as String] = true
        let status = SecItemCopyMatching(read as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data {
            key = try P256.KeyAgreement.PrivateKey(rawRepresentation: data)
        } else if status == errSecItemNotFound {
            let generated = P256.KeyAgreement.PrivateKey()
            var item = query
            item[kSecValueData as String] = generated.rawRepresentation
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let added = SecItemAdd(item as CFDictionary, nil)
            guard added == errSecSuccess else { throw ConnectionFailure.keychain(added) }
            key = generated
        } else {
            throw ConnectionFailure.keychain(status)
        }
    }

    var suffix: String {
        SHA256.hash(data: key.publicKey.x963Representation).prefix(4)
            .map { String(format: "%02x", $0) }.joined()
    }
}

struct SessionHello: Codable {
    let identity: Data
    let ephemeral: Data
    let name: String

    var commitment: Data {
        Data(SHA256.hash(data: identity + ephemeral + Data(name.utf8)))
    }
}

enum SecureMessage: Codable {
    case ready(needsConfirmation: Bool, format: MediaFormat? = nil)
    case approved(PlaybackState, format: MediaFormat? = nil)
    case denied
    case command(PlaybackCommand)
    case state(PlaybackState)
    case setFormat(MediaFormat, requestID: UUID)
    case formatState(MediaFormat, requestID: UUID?)
    case ping
}

enum WirePacket: Codable {
    case commitment(Data)
    case hello(SessionHello)
    case encrypted(sequence: UInt64, box: Data)
}

/// First-use verification uses a six-digit authentication string. A commitment
/// precedes the server's hello so neither side can adapt its key to the other's
/// revealed ephemeral key. Static and fresh ephemeral ECDH secrets bind the
/// session to remembered installations and give each connection fresh keys.
/// CryptoKit provides all cryptographic primitives.
final class SessionSecurity {
    let hello: SessionHello
    private let identity: InstallationIdentity
    private let ephemeral = P256.KeyAgreement.PrivateKey()
    private let controller: Bool
    private var sendKey: SymmetricKey?
    private var receiveKey: SymmetricKey?
    private var sendSequence: UInt64 = 0
    private var receiveSequence: UInt64 = 0
    private(set) var code: String?

    init(identity: InstallationIdentity, name: String, controller: Bool) {
        self.identity = identity
        self.controller = controller
        hello = SessionHello(identity: identity.key.publicKey.x963Representation,
                             ephemeral: ephemeral.publicKey.x963Representation,
                             name: name)
    }

    func establish(with peer: SessionHello) throws {
        guard sendKey == nil, peer.name.utf8.count <= 256 else { throw ConnectionFailure.invalidMessage }
        let peerIdentity = try P256.KeyAgreement.PublicKey(x963Representation: peer.identity)
        let peerEphemeral = try P256.KeyAgreement.PublicKey(x963Representation: peer.ephemeral)
        let staticSecret = try identity.key.sharedSecretFromKeyAgreement(with: peerIdentity)
        let freshSecret = try ephemeral.sharedSecretFromKeyAgreement(with: peerEphemeral)
        let material = staticSecret.withUnsafeBytes { Data($0) } + freshSecret.withUnsafeBytes { Data($0) }
        let transcript = controller ? hello.commitment + peer.commitment : peer.commitment + hello.commitment
        let salt = Data(SHA256.hash(data: transcript))
        let key = SymmetricKey(data: material)
        func derive(_ purpose: String) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: key, salt: salt,
                                   info: Data(("Wingman v1 " + purpose).utf8), outputByteCount: 32)
        }
        let controllerKey = derive("controller")
        let turntableKey = derive("turntable")
        sendKey = controller ? controllerKey : turntableKey
        receiveKey = controller ? turntableKey : controllerKey
        let number = derive("confirmation").withUnsafeBytes { bytes in
            bytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        }
        code = String(format: "%06u", number % 1_000_000)
    }

    private func authData(_ sequence: UInt64) -> Data {
        var value = sequence.bigEndian
        return withUnsafeBytes(of: &value) { Data($0) }
    }

    func seal(_ message: SecureMessage) throws -> WirePacket {
        guard let key = sendKey else { throw ConnectionFailure.invalidMessage }
        let data = try JSONEncoder().encode(message)
        let sealed = try AES.GCM.seal(data, using: key, authenticating: authData(sendSequence))
        guard let combined = sealed.combined else { throw ConnectionFailure.invalidMessage }
        let packet = WirePacket.encrypted(sequence: sendSequence, box: combined)
        sendSequence += 1
        return packet
    }

    func open(sequence: UInt64, box: Data) throws -> SecureMessage {
        guard let key = receiveKey, sequence == receiveSequence else { throw ConnectionFailure.invalidMessage }
        let data = try AES.GCM.open(AES.GCM.SealedBox(combined: box), using: key,
                                    authenticating: authData(sequence))
        let message = try JSONDecoder().decode(SecureMessage.self, from: data)
        receiveSequence += 1
        return message
    }
}
