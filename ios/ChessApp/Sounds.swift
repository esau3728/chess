import AVFoundation

/// Short game sounds. The files are made by ios/tools/make_sounds.py.
/// They follow the phone's silent switch and mix with other audio.
@MainActor
final class Sounds {
    static let shared = Sounds()

    enum Effect: String, CaseIterable {
        case move, capture, castle, check, start, win, loss, draw, checkmate, timeout, lowtime
    }

    private var players: [Effect: AVAudioPlayer] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for e in Effect.allCases {
            guard let url = Bundle.main.url(forResource: e.rawValue, withExtension: "wav"),
                  let p = try? AVAudioPlayer(contentsOf: url) else { continue }
            p.prepareToPlay()
            players[e] = p
        }
    }

    func play(_ e: Effect, after seconds: Double = 0) {
        guard let p = players[e] else { return }
        if seconds > 0 {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(seconds))
                p.currentTime = 0
                p.play()
            }
        } else {
            p.currentTime = 0
            p.play()
        }
    }
}
