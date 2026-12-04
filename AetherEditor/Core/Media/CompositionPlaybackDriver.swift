import Combine
import QuartzCore
import UIKit

@MainActor
final class CompositionPlaybackDriver: NSObject, ObservableObject {
    @Published private(set) var frame = 0
    @Published private(set) var isPlaying = false

    private var clock = CompositionPlaybackClock(frameRate: 30, durationFrames: 1)
    private var displayLink: CADisplayLink?

    func configure(frameRate: Int, durationFrames: Int, initialFrame: Int, loopEnabled: Bool) {
        stop()
        clock = CompositionPlaybackClock(
            frameRate: frameRate,
            durationFrames: durationFrames,
            initialFrame: initialFrame,
            loopEnabled: loopEnabled
        )
        frame = clock.anchorFrame
    }

    func play() {
        guard !isPlaying else { return }
        if !clock.loopEnabled, frame >= clock.durationFrames - 1 {
            clock.seek(to: 0, at: CACurrentMediaTime())
            frame = 0
        }
        clock.play(at: CACurrentMediaTime())
        isPlaying = true
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func pause() {
        guard isPlaying else {
            displayLink?.invalidate()
            displayLink = nil
            return
        }
        frame = clock.pause(at: CACurrentMediaTime())
        isPlaying = false
        displayLink?.invalidate()
        displayLink = nil
    }

    func seek(to frame: Int) {
        clock.seek(to: frame, at: CACurrentMediaTime())
        self.frame = clock.frame(at: CACurrentMediaTime())
    }

    func setLoopEnabled(_ enabled: Bool) {
        clock.loopEnabled = enabled
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        clock.stop()
        frame = 0
        isPlaying = false
    }

    @objc private func tick(_ link: CADisplayLink) {
        let nextFrame = clock.frame(at: link.timestamp)
        if nextFrame != frame {
            frame = nextFrame
        }
        if !clock.loopEnabled, nextFrame >= clock.durationFrames - 1 {
            pause()
        }
    }
}
