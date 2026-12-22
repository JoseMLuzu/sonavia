import Foundation
import AVFoundation
import Combine

/// Main-thread rendezvous between a visible mechanism and prepared local audio.
final class PlaybackCue: ObservableObject {
    private var owner: UUID?
    private var pending: String?
    private var request = UUID()
    private var completion: (() -> Void)?

    fileprivate weak var output: AVAudioPlayer? {
        didSet { output?.isMeteringEnabled = owner != nil }
    }

    func outputLevel() -> Double {
        guard let audio = output, audio.isPlaying, audio.isMeteringEnabled else { return 0 }
        audio.updateMeters()
        let db = (0..<audio.numberOfChannels).map { audio.averagePower(forChannel: $0) }.max() ?? -160
        return min(1, max(0, (Double(db) + 42) / 34))
    }

    func attach(_ id: UUID) {
        owner = id
        output?.isMeteringEnabled = true
    }

    func detach(_ id: UUID) {
        guard owner == id else { return }
        owner = nil
        output?.isMeteringEnabled = false
        release()
    }

    func select(_ album: String?) {
        completion = nil
        pending = owner == nil ? nil : album
        guard pending != nil else { return }
        // Safety net if SwiftUI coalesces rapid selections into no visible change.
        request = UUID()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self, request] in
            if self?.request == request { self?.release() }
        }
    }

    func whenReady(_ action: @escaping () -> Void) {
        if pending == nil { action() } else { completion = action }
    }

    func finish(_ id: UUID, album: String?) {
        guard id == owner, album == pending else { return }
        release()
    }

    private func release() {
        pending = nil
        let action = completion
        completion = nil
        action?()
    }
}

protocol RecordPlayer: AnyObject {
    var cue: PlaybackCue { get }
    var state: PlaybackState { get }
    var onState: ((PlaybackState) -> Void)? { get set }
    func handle(_ command: PlaybackCommand)
}

/// The turntable owns this player. The controller only receives its snapshots.
final class LocalAudioPlayer: NSObject, RecordPlayer, AVAudioPlayerDelegate {
    let cue = PlaybackCue()
    private let catalog: AlbumCatalog
    private var player: AVAudioPlayer?
    private var album: Album?
    private var trackIndex = 0
    private var queue = AlbumQueue()
    private var loadGeneration = UUID()
    private var timer: Timer?
    private var interruptionObserver: NSObjectProtocol?
    private var resumeAfterInterruption = false

    private(set) var state = PlaybackState(shuffleEnabled: false, repeatMode: .off) {
        didSet { if state != oldValue { onState?(state) } }
    }
    var onState: ((PlaybackState) -> Void)?

    init(catalog: AlbumCatalog) {
        self.catalog = catalog
        super.init()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateProgress()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            self?.interrupted(notification)
        }
    }

    deinit {
        timer?.invalidate()
        if let observer = interruptionObserver { NotificationCenter.default.removeObserver(observer) }
    }

    func handle(_ command: PlaybackCommand) {
        // Explicit remote/local actions supersede any automatic interruption resume.
        resumeAfterInterruption = false
        switch command {
        case .playAlbum(let id):
            guard let selected = catalog.album(id: id), !selected.tracks.isEmpty else {
                state.error = "This album is unavailable on this device."
                return
            }
            album = selected
            queue.configure(count: selected.tracks.count, shuffled: state.shuffleEnabled == true)
            if let index = queue.current { loadTrack(index: index) }
        case .playTrack(let id, let track):
            guard let selected = catalog.album(id: id),
                  let index = selected.tracks.firstIndex(where: { $0.id == track }) else {
                state.error = "This track is unavailable on this device."
                return
            }
            album = selected
            queue.configure(count: selected.tracks.count, startingAt: index, shuffled: state.shuffleEnabled == true)
            loadTrack(index: index)
        case .play:
            if state.phase == .finished, let index = queue.restart() {
                loadTrack(index: index)
            } else if state.phase == .paused {
                if let player = player {
                    startWhenReady(player)
                } else if album != nil {
                    loadTrack(index: trackIndex)
                }
            }
        case .pause:
            if state.phase == .loading {
                invalidateLoad()
                state.phase = .paused
            } else if state.phase == .playing {
                player?.pause()
                updateProgress()
                state.phase = .paused
            }
        case .previous:
            if let index = queue.previous() { loadTrack(index: index) }
        case .seek(let seconds):
            guard seconds.isFinite, let player = player,
                  state.phase == .playing || state.phase == .paused else { return }
            player.currentTime = min(max(0, seconds), max(0, player.duration - 0.01))
            state.elapsed = player.currentTime
        case .eject:
            cue.select(nil)
            invalidateLoad()
            player?.stop()
            player = nil
            album = nil
            trackIndex = 0
            queue = AlbumQueue()
            state = PlaybackState(shuffleEnabled: state.shuffleEnabled, repeatMode: state.repeatMode)
        case .next:
            advance()
        case .setShuffle(let enabled):
            guard state.shuffleEnabled != enabled else { return }
            state.shuffleEnabled = enabled
            if let album = album {
                queue.configure(count: album.tracks.count, startingAt: trackIndex, shuffled: enabled)
            }
        case .setRepeat(let mode):
            state.repeatMode = mode
        }
    }

    private func advance() {
        if let index = queue.advance(repeatsAlbum: state.repeatMode == .album) {
            loadTrack(index: index)
        } else if album != nil {
            finishAlbum()
        }
    }

    private func invalidateLoad() {
        loadGeneration = UUID()
    }

    private func loadTrack(index: Int) {
        guard let album = album, album.tracks.indices.contains(index) else { return }
        invalidateLoad()
        player?.stop()
        player = nil
        trackIndex = index
        let track = album.tracks[index]
        if state.albumID != album.id { cue.select(album.id) }
        state = PlaybackState(albumID: album.id, trackID: track.id, phase: .loading,
                              elapsed: 0, duration: track.duration,
                              shuffleEnabled: state.shuffleEnabled, repeatMode: state.repeatMode)
        let generation = loadGeneration
        let url = catalog.resource(named: track.audioFile)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let audio = url.flatMap { try? AVAudioPlayer(contentsOf: $0) }
            let ready = audio?.prepareToPlay() == true
            DispatchQueue.main.async {
                guard let self = self, self.loadGeneration == generation else { return }
                guard ready, let audio = audio else {
                    self.state.phase = .paused
                    self.state.error = "Could not load this track. Tap Play to retry."
                    return
                }
                audio.delegate = self
                self.player = audio
                self.cue.output = audio
                self.state.duration = audio.duration
                self.startWhenReady(audio)
            }
        }
    }

    private func startWhenReady(_ audio: AVAudioPlayer) {
        let generation = loadGeneration
        state.phase = .loading
        cue.whenReady { [weak self, weak audio] in
            guard let self = self, let audio = audio, self.loadGeneration == generation,
                  self.player === audio, self.state.phase == .loading else { return }
            self.start(audio)
        }
    }

    private func start(_ audio: AVAudioPlayer) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            guard audio.play() else { throw CocoaError(.fileReadUnknown) }
            state.error = nil
            state.phase = .playing
        } catch {
            state.phase = .paused
            state.error = "Audio could not start. Tap Play to retry."
        }
    }

    private func updateProgress() {
        guard state.phase == .playing, let player = player else { return }
        state.elapsed = player.currentTime
    }

    private func finishAlbum() {
        invalidateLoad()
        player?.stop()
        player = nil
        state.elapsed = state.duration
        state.phase = .finished
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard player === self.player else { return }
        if flag {
            if state.repeatMode == .track { loadTrack(index: trackIndex) }
            else { advance() }
        } else {
            self.player = nil
            state.phase = .paused
            state.error = "The audio stopped unexpectedly."
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        guard player === self.player else { return }
        self.player = nil
        state.phase = .paused
        state.error = "The track could not be decoded."
    }

    private func interrupted(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            let wasPlaying = state.phase == .playing || state.phase == .loading
            if wasPlaying { handle(.pause) }
            resumeAfterInterruption = wasPlaying
        } else {
            let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            if resumeAfterInterruption, AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                handle(.play)
            }
            resumeAfterInterruption = false
        }
    }
}

/// RMS envelope of the bundled track. Read in chunks off the playback thread.
enum TrackEnvelope {
    static func read(_ url: URL, bins: Int = 128) async -> [Double] {
        let work = Task.detached(priority: .utility) { () -> [Double] in
            guard let file = try? AVAudioFile(forReading: url), file.length > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8192)
            else { return [] }
            let length = file.length
            var energy = [Double](repeating: 0, count: bins)
            var counts = [Int](repeating: 0, count: bins)
            while file.framePosition < length {
                let offset = file.framePosition
                guard !Task.isCancelled, (try? file.read(into: buffer)) != nil,
                      buffer.frameLength > 0, let channels = buffer.floatChannelData else { return [] }
                for frame in stride(from: 0, to: Int(buffer.frameLength), by: 8) {
                    let index = min(bins - 1, Int((offset + Int64(frame)) * Int64(bins) / length))
                    for channel in 0..<Int(buffer.format.channelCount) {
                        let value = Double(channels[channel][frame])
                        energy[index] += value * value
                    }
                    counts[index] += 1
                }
            }
            let rms = zip(energy, counts).map { sqrt($0 / Double(max(1, $1))) }
            let peak = max(0.00001, rms.max() ?? 0)
            return rms.map { $0 / peak }
        }
        return await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
    }
}
