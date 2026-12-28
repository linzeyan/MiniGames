import AVFoundation
import Foundation

/// Plays the looping chiptune BGM and short sound effects from the app
/// bundle, and owns the mute setting.
final class AudioManager {
    static let shared = AudioManager()

    private let mixer = AudioMixer()
    private var currentMusic: (name: String, volume: Float)?
    private let settings: SettingsStore

    init(settings: SettingsStore = SettingsStore()) {
        self.settings = settings
        // Ambient: respects the silent switch and mixes with other audio.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    /// Music and effects are separate switches: players often want the
    /// gameplay cues without a soundtrack over their own music.
    var isMusicEnabled: Bool {
        get { settings.isMusicEnabled }
        set {
            settings.isMusicEnabled = newValue
            if newValue {
                if let currentMusic { playMusic(currentMusic.name, volume: currentMusic.volume) }
            } else {
                mixer.pauseMusic()
            }
        }
    }

    var isSoundEffectsEnabled: Bool {
        get { settings.isSoundEffectsEnabled }
        set { settings.isSoundEffectsEnabled = newValue }
    }

    /// Starts (or resumes) a looping music track. Calling again with the
    /// track that is already playing is a no-op, so screens can all declare
    /// the BGM they want without restarting it.
    func playMusic(_ name: String, volume: Float = 0.3) {
        currentMusic = (name, volume)
        guard isMusicEnabled else { return }
        mixer.playMusic(name, volume: volume)
    }

    /// Plays a bundled effect, caching the player per file. Missing files are
    /// logged instead of crashing so placeholder builds stay runnable.
    /// `volume` lets a game reuse an effect as a quieter cue.
    func play(_ name: String, ext: String = "wav", volume: Float = 1) {
        guard isSoundEffectsEnabled else { return }
        mixer.play(name, ext: ext, volume: volume)
    }
}

nonisolated final class AudioMixer: @unchecked Sendable {
    private static let stale: TimeInterval = 0.2
    static let musicExtension = "m4a"
    private let queue = DispatchQueue(label: "com.zeyanlin.smallgame.audio", qos: .userInitiated)
    private var players: [String: AVAudioPlayer] = [:]
    private var musicPlayer: AVAudioPlayer?

    func play(_ name: String, ext: String, volume: Float) {
        let asked = Date()
        queue.async { [self] in
            guard Date().timeIntervalSince(asked) < Self.stale else { return }
            if let cached = players[name] {
                cached.volume = volume
                cached.currentTime = 0
                cached.play()
                return
            }
            guard let url = Bundle.main.url(forResource: name, withExtension: ext),
                  let player = try? AVAudioPlayer(contentsOf: url) else {
                print("AudioManager: missing sound '\(name).\(ext)'")
                return
            }
            players[name] = player
            player.volume = volume
            player.play()
        }
    }

    func playMusic(_ name: String, volume: Float) {
        queue.async { [self] in
            if let musicPlayer, musicPlayer.url?.lastPathComponent == "\(name).\(Self.musicExtension)" {
                musicPlayer.volume = volume
                if !musicPlayer.isPlaying { musicPlayer.play() }
                return
            }
            guard let url = Bundle.main.url(forResource: name, withExtension: Self.musicExtension),
                  let player = try? AVAudioPlayer(contentsOf: url) else {
                print("AudioManager: missing music '\(name).\(Self.musicExtension)'")
                return
            }
            musicPlayer?.stop()
            player.numberOfLoops = -1
            player.volume = volume
            player.play()
            musicPlayer = player
        }
    }

    func pauseMusic() {
        queue.async { [self] in musicPlayer?.pause() }
    }
}
