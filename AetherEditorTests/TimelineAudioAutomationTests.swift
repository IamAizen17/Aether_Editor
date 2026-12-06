import XCTest
@testable import AetherEditor

final class TimelineAudioAutomationTests: XCTestCase {
    func testFractionalFrameEvaluationProducesContinuousBezierGain() throws {
        let keyframes = [
            TimelineKeyframe(frame: 0, property: "audioVolume", values: [0],
                easeOutSpeed: [0], easeOutInfluence: [0.45]),
            TimelineKeyframe(frame: 60, property: "audioVolume", values: [1],
                easeInSpeed: [0], easeInInfluence: [0.45])
        ]
        let atThirty = try XCTUnwrap(TimelineGraphEngine.evaluate(
            keyframes: keyframes, property: "audioVolume", at: 30, fallback: [0]
        ).first)
        let atHalfFrame = try XCTUnwrap(TimelineGraphEngine.evaluate(
            keyframes: keyframes, property: "audioVolume", at: 30.5, fallback: [0]
        ).first)
        let atThirtyOne = try XCTUnwrap(TimelineGraphEngine.evaluate(
            keyframes: keyframes, property: "audioVolume", at: 31, fallback: [0]
        ).first)
        XCTAssertGreaterThan(atHalfFrame, atThirty)
        XCTAssertLessThan(atHalfFrame, atThirtyOne)
        XCTAssertTrue(atHalfFrame.isFinite)
    }

    func testAdaptiveSamplerEnforcesIntervalAndRefinesNonFiniteCurveProbes() {
        let frames = TimelineGraphEngine.adaptiveSampleFrames(
            between: [0, 240],
            maximumInterval: 6,
            tolerance: 0.001,
            valueAt: { frame in
                if frame == 120 { return .nan }
                let progress = Double(frame) / 240
                return progress * progress
            }
        )
        XCTAssertTrue(frames.contains(120))
        XCTAssertEqual(frames.first, 0)
        XCTAssertEqual(frames.last, 240)
        XCTAssertLessThanOrEqual(zip(frames, frames.dropFirst()).map { $1 - $0 }.max() ?? 0, 6)
    }
}

