import Foundation

struct TimelineClip: Codable, Identifiable, Equatable {
    var id: UUID
    var mediaID: UUID
    var trackIndex: Int
    var startFrame: Int
    var sourceStartFrame: Int
    var durationFrames: Int
    var playbackRate: Double

    var endFrame: Int { startFrame + durationFrames }

    init(
        id: UUID = UUID(),
        mediaID: UUID,
        trackIndex: Int,
        startFrame: Int = 0,
        sourceStartFrame: Int = 0,
        durationFrames: Int,
        playbackRate: Double = 1
    ) {
        self.id = id
        self.mediaID = mediaID
        self.trackIndex = max(trackIndex, 0)
        self.startFrame = max(startFrame, 0)
        self.sourceStartFrame = max(sourceStartFrame, 0)
        self.durationFrames = max(durationFrames, 1)
        self.playbackRate = playbackRate.isFinite ? min(max(playbackRate, 0.05), 16) : 1
    }
}

struct TimelineMarker: Codable, Identifiable, Equatable {
    var id: UUID
    var frame: Int
    var title: String
    var color: String

    var positionInFrames: Int { frame }

    init(id: UUID = UUID(), frame: Int, title: String = "", color: String = "Orange") {
        self.id = id
        self.frame = max(frame, 0)
        self.title = title
        self.color = color
    }

    func timeSeconds(frameRate: Int) -> Double {
        TimelineTimebase.seconds(for: frame, frameRate: frameRate)
    }
}

enum TimelineTimebase {
    static func normalizedFrameRate(_ frameRate: Int) -> Int {
        min(max(frameRate, 1), 240)
    }

    static func frame(for seconds: Double, frameRate: Int) -> Int {
        guard seconds.isFinite else { return 0 }
        return max(Int((max(seconds, 0) * Double(normalizedFrameRate(frameRate))).rounded()), 0)
    }

    static func seconds(for frame: Int, frameRate: Int) -> Double {
        Double(max(frame, 0)) / Double(normalizedFrameRate(frameRate))
    }

    static func timecode(for frame: Int, frameRate: Int) -> String {
        let fps = normalizedFrameRate(frameRate)
        let safeFrame = max(frame, 0)
        let totalSeconds = safeFrame / fps
        return String(format: "%02d:%02d:%02d:%02d", totalSeconds / 3600, (totalSeconds / 60) % 60, totalSeconds % 60, safeFrame % fps)
    }
}

enum TimelineEngine {
    static func ensureClips(
        media: [MediaAsset],
        existing: [TimelineClip],
        frameRate: Int,
        defaultDurationFrames: Int
    ) -> [TimelineClip] {
        let fps = TimelineTimebase.normalizedFrameRate(frameRate)
        let duration = max(defaultDurationFrames, fps)
        let validMediaIDs = Set(media.map(\.id))
        let retained = existing.filter { validMediaIDs.contains($0.mediaID) }
        let grouped = Dictionary(grouping: retained, by: \.mediaID)
        return media.enumerated().flatMap { index, asset -> [TimelineClip] in
            guard let existingClips = grouped[asset.id], !existingClips.isEmpty else {
                return [TimelineClip(mediaID: asset.id, trackIndex: index, durationFrames: duration)]
            }
            return existingClips.map { clip in
                var normalized = clip
                normalized.trackIndex = index
                normalized.durationFrames = max(normalized.durationFrames, 1)
                normalized.playbackRate = normalized.playbackRate.isFinite ? min(max(normalized.playbackRate, 0.05), 16) : 1
                return normalized
            }
        }
    }

    static func toggleMarker(_ markers: [TimelineMarker], at frame: Int) -> [TimelineMarker] {
        let target = max(frame, 0)
        if markers.contains(where: { $0.frame == target }) {
            return markers.filter { $0.frame != target }.sorted { $0.frame < $1.frame }
        }
        return (markers + [TimelineMarker(frame: target)]).sorted { $0.frame < $1.frame }
    }

    static func move(_ clip: TimelineClip, to startFrame: Int) -> TimelineClip {
        var moved = clip
        moved.startFrame = max(startFrame, 0)
        return moved
    }

    static func trimStart(_ clip: TimelineClip, to frame: Int) -> TimelineClip? {
        let delta = max(frame, clip.startFrame) - clip.startFrame
        guard delta < clip.durationFrames else { return nil }
        var trimmed = clip
        trimmed.startFrame += delta
        trimmed.sourceStartFrame += Int((Double(delta) * clip.playbackRate).rounded())
        trimmed.durationFrames -= delta
        return trimmed
    }

    static func trimEnd(_ clip: TimelineClip, to frame: Int) -> TimelineClip? {
        let newDuration = frame - clip.startFrame
        guard newDuration > 0 else { return nil }
        var trimmed = clip
        trimmed.durationFrames = min(newDuration, clip.durationFrames)
        return trimmed
    }

    static func split(_ clip: TimelineClip, at frame: Int) -> (TimelineClip, TimelineClip)? {
        guard frame > clip.startFrame, frame < clip.endFrame else { return nil }
        let leftDuration = frame - clip.startFrame
        var left = clip
        left.durationFrames = leftDuration
        var right = clip
        right.id = UUID()
        right.startFrame = frame
        right.sourceStartFrame += Int((Double(leftDuration) * clip.playbackRate).rounded())
        right.durationFrames = clip.durationFrames - leftDuration
        return (left, right)
    }


    static func pullToPlayhead(_ clips: [TimelineClip], frame: Int, preserveSpacing: Bool) -> [TimelineClip] {
        guard let earliest = clips.map(\.startFrame).min() else { return clips }
        let delta = max(frame, 0) - earliest
        return clips.map { clip in
            move(clip, to: preserveSpacing ? clip.startFrame + delta : frame)
        }
    }

    static func align(_ clips: [TimelineClip], edge: String) -> [TimelineClip] {
        guard !clips.isEmpty else { return clips }
        let overallLeft = clips.map(\.startFrame).min() ?? 0
        let overallRight = clips.map(\.endFrame).max() ?? overallLeft
        let overallCenter = (overallLeft + overallRight) / 2
        let layerGroups = Dictionary(grouping: clips, by: \.mediaID)

        return layerGroups.values.flatMap { layerClips in
            let layerLeft = layerClips.map(\.startFrame).min() ?? 0
            let layerRight = layerClips.map(\.endFrame).max() ?? layerLeft
            let layerCenter = (layerLeft + layerRight) / 2
            let rawOffset: Int
            switch edge {
            case "left": rawOffset = overallLeft - layerLeft
            case "center": rawOffset = overallCenter - layerCenter
            case "right": rawOffset = overallRight - layerRight
            default: rawOffset = 0
            }
            let offset = max(rawOffset, -layerLeft)
            return layerClips.map { clip in
                move(clip, to: clip.startFrame + offset)
            }
        }.sorted { $0.trackIndex == $1.trackIndex ? $0.startFrame < $1.startFrame : $0.trackIndex < $1.trackIndex }
    }

    static func snappedFrame(_ frame: Int, candidates: [Int], tolerance: Int) -> Int {
        let threshold = max(tolerance, 0)
        guard let nearest = candidates.min(by: { abs($0 - frame) < abs($1 - frame) }),
              abs(nearest - frame) <= threshold else { return max(frame, 0) }
        return max(nearest, 0)
    }
}
