import Foundation
import AVFoundation

protocol RecordPlayer: AnyObject {
    var state: PlaybackState { get }
    var onState: ((PlaybackState) -> Void)? { get set }
    func handle(_ command: PlaybackCommand)
}

/// The turntable owns this player. The controller only receives its snapshots.
final class LocalAudioPlayer: NSObject, RecordPlayer, AVAudioPlayerDelegate {
    private let catalog: AlbumCatalog
    private var player: AVAudioPlayer?
    private var album: Album?
    private var trackIndex = 0
    private var pendingLoad: DispatchWorkItem?
    private var loadGeneration = UUID()
    private var timer: Timer?
    private var interruptionObserver: NSObjectProtocol?
    private var resumeAfterInterruption = false

    private(set) var state = PlaybackState() {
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
        pendingLoad?.cancel()
        if let observer = interruptionObserver { NotificationCenter.default.removeObserver(observer) }
    }

    func handle(_ command: PlaybackCommand) {
        // Explicit remote/local actions supersede any automatic interruption resume.
        resumeAfterInterruption = false
        switch command {
        case .playAlbum(let id):
            guard let selected = catalog.album(id: id), !selected.tracks.isEmpty else {
                state.error = "This record is unavailable on the turntable."
                return
            }
            album = selected
            loadTrack(index: 0, animate: true)
        case .playTrack(let id, let track):
            guard let selected = catalog.album(id: id),
                  let index = selected.tracks.firstIndex(where: { $0.id == track }) else {
                state.error = "This track is unavailable on the turntable."
                return
            }
            let changingAlbum = album?.id != id
            album = selected
            loadTrack(index: index, animate: changingAlbum)
        case .play:
            if state.phase == .finished, album != nil {
                loadTrack(index: 0, animate: false)
            } else if state.phase == .paused {
                if let player = player {
                    start(player)
                } else if album != nil {
                    loadTrack(index: trackIndex, animate: false)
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
        case .next:
            if let album = album, trackIndex + 1 < album.tracks.count {
                loadTrack(index: trackIndex + 1, animate: false)
            } else if album != nil {
                finishAlbum()
            }
        }
    }

    private func invalidateLoad() {
        pendingLoad?.cancel()
        pendingLoad = nil
        loadGeneration = UUID()
    }

    private func loadTrack(index: Int, animate: Bool) {
        guard let album = album, album.tracks.indices.contains(index) else { return }
        invalidateLoad()
        player?.stop()
        player = nil
        trackIndex = index
        let track = album.tracks[index]
        state = PlaybackState(albumID: album.id, trackID: track.id, phase: .loading,
                              elapsed: 0, duration: track.duration)
        let generation = loadGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.loadGeneration == generation else { return }
            self.pendingLoad = nil
            self.prepare(track)
        }
        pendingLoad = work
        // A brief cancellable cueing interval also allows the sleeve/record animation.
        DispatchQueue.main.asyncAfter(deadline: .now() + (animate ? 0.65 : 0.08), execute: work)
    }

    private func prepare(_ track: Track) {
        do {
            guard let url = catalog.resource(named: track.audioFile) else {
                throw CocoaError(.fileNoSuchFile)
            }
            let audio = try AVAudioPlayer(contentsOf: url)
            audio.delegate = self
            audio.prepareToPlay()
            player = audio
            state.duration = audio.duration
            start(audio)
        } catch {
            state.phase = .paused
            state.error = "Could not load this track. Tap Play to retry."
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
        if flag { handle(.next) }
        else {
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
            let wasPlaying = state.phase == .playing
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
