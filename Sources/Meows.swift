import AVFoundation
import Foundation

final class MeowPlayer {
    private var player: AVAudioPlayer?
    private var lastPlayed = Date.distantPast
    func meow(catID: String, enabled: Bool, volume: Double) {
        guard enabled, Date().timeIntervalSince(lastPlayed) > 2.5 else { return }
        let name = "meow-soft"
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds") else { return }
        do {
            player = try AVAudioPlayer(contentsOf: url)
            player?.enableRate = true
            player?.rate = ["hanji":1.03, "ganma":0.96, "olen":1.08, "tudou":0.91][catID] ?? 1
            player?.volume = Float(min(1, max(0, volume)))
            player?.prepareToPlay(); player?.play(); lastPlayed = Date()
        } catch { /* Audio is optional; interaction remains usable if the device is unavailable. */ }
    }
}
