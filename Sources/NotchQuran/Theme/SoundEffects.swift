import AppKit

@MainActor
enum SoundEffects {
    private static var subtleClickSound: NSSound? = {
        // Use macOS built-in "Tink" at very low volume for an ultra-subtle tactile tick
        guard let sound = NSSound(named: NSSound.Name("Tink"))?.copy() as? NSSound else {
            return nil
        }
        sound.volume = 0.08
        return sound
    }()

    static func playClick(enabled: Bool) {
        guard enabled, let sound = subtleClickSound else { return }
        if sound.isPlaying {
            sound.stop()
        }
        sound.currentTime = 0
        sound.play()
    }
}
