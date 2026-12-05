import AVFoundation
import Combine
import Foundation
import ImageIO
import UIKit
import os

enum PreviewFrameCacheLevel: Int, Equatable {
    case disk
    case memory
}

struct PreviewFrameCacheRange: Identifiable, Equatable {
    var startFrame: Int
    var endFrame: Int
    let level: PreviewFrameCacheLevel

    var id: String { "\(level.rawValue)-\(startFrame)-\(endFrame)" }
}

@MainActor
final class PreviewFrameCache: ObservableObject {
    private static let performanceLog = OSLog(
        subsystem: Bundle.main.bundleIdentifier ?? "com.aether.editor",
        category: "PreviewPerformance"
    )
    private static var isMainThreadForDiagnostics: Bool { Thread.isMainThread }
    @Published private(set) var cachedFrameCount = 0

    private let memory = NSCache<NSString, UIImage>()
    private var prefetchTask: Task<Void, Never>?
    private var activeProjectID: UUID?
    private var memoryWarningObserver: NSObjectProtocol?
    private var mediaFrameKeys: [String: (projectID: UUID, mediaID: UUID, frame: Int)] = [:]
    private var precompositionFrameKeys: [String: (projectID: UUID, compositionID: UUID, revision: Int, frame: Int, cacheVariant: String)] = [:]
    private struct PrecompositionIndexKey: Hashable {
        let projectID: UUID
        let compositionID: UUID
        let revision: Int
        let cacheVariant: String
    }
    private var precompositionFrameIndex: [PrecompositionIndexKey: [Int]] = [:]
    private let fileManager = FileManager.default

    init() {
        let lowMemoryDevice = ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024
        memory.countLimit = lowMemoryDevice ? 18 : 32
        memory.totalCostLimit = lowMemoryDevice ? 40 * 1_024 * 1_024 : 72 * 1_024 * 1_024
        memoryWarningObserver = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.memory.removeAllObjects()
                self?.mediaFrameKeys.removeAll()
                self?.precompositionFrameKeys.removeAll()
                self?.precompositionFrameIndex.removeAll()
            }
        }
    }

    deinit {
        if let memoryWarningObserver { NotificationCenter.default.removeObserver(memoryWarningObserver) }
        prefetchTask?.cancel()
    }

    func configure(projectID: UUID) {
        activeProjectID = projectID
    }

    func image(projectID: UUID, mediaID: UUID, sourceFrame: Int) async -> UIImage? {
        let key = memoryKey(projectID: projectID, mediaID: mediaID, frame: sourceFrame)
        if let image = memory.object(forKey: key as NSString) { return image }
        guard let url = frameURL(projectID: projectID, mediaID: mediaID, frame: sourceFrame) else { return nil }
        let image = await Self.decodeImage(at: url, priority: .userInitiated)
        guard let image else { return nil }
        memory.setObject(image, forKey: key as NSString, cost: imageCost(image))
        mediaFrameKeys[key] = (projectID, mediaID, sourceFrame)
        return image
    }

    func cacheMediaFrame(_ image: UIImage, projectID: UUID, mediaID: UUID, frame: Int) async {
        await store(image, projectID: projectID, mediaID: mediaID, frame: frame)
    }

    func retainMediaFrames(projectID: UUID, mediaID: UUID, keeping range: ClosedRange<Int>) async {
        await prune(projectID: projectID, mediaID: mediaID, keeping: range)
    }

    func retainPrecompositionFrames(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        keeping range: ClosedRange<Int>,
        cacheVariant: String = "default"
    ) async {
        let variant = normalizedCacheVariant(cacheVariant)
        let staleKeys = precompositionFrameKeys.compactMap { key, metadata in
            metadata.projectID == projectID && metadata.compositionID == compositionID && metadata.revision == revision && (metadata.cacheVariant != variant || !range.contains(metadata.frame)) ? key : nil
        }
        for key in staleKeys {
            memory.removeObject(forKey: key as NSString)
            precompositionFrameKeys.removeValue(forKey: key)
        }
        let indexKey = PrecompositionIndexKey(projectID: projectID, compositionID: compositionID, revision: revision, cacheVariant: variant)
        precompositionFrameIndex = precompositionFrameIndex.filter {
            $0.key.projectID != projectID ||
            $0.key.compositionID != compositionID ||
            ($0.key.revision == revision && $0.key.cacheVariant == variant)
        }
        precompositionFrameIndex[indexKey]?.removeAll { !range.contains($0) }
        guard let directory = precompositionDirectory(projectID: projectID, compositionID: compositionID, revision: revision, cacheVariant: variant) else { return }
        let keepRange = range
        await Task.detached(priority: .utility) {
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.pathExtension.lowercased() == "jpg" {
                guard let frame = Int(file.deletingPathExtension().lastPathComponent), !keepRange.contains(frame) else { continue }
                try? FileManager.default.removeItem(at: file)
            }
            let revisionDirectory = directory.deletingLastPathComponent()
            let revisionFiles = (try? FileManager.default.contentsOfDirectory(at: revisionDirectory, includingPropertiesForKeys: nil)) ?? []
            for child in revisionFiles {
                if child.pathExtension.lowercased() == "jpg" {
                    try? FileManager.default.removeItem(at: child)
                } else if child.lastPathComponent != variant,
                          (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    try? FileManager.default.removeItem(at: child)
                }
            }
        }.value
    }

    func prefetchAhead(
        url: URL,
        projectID: UUID,
        mediaID: UUID,
        sourceStartFrame: Int,
        frameRate: Int,
        frameCount: Int = 36,
        idleDelay: UInt64 = 0
    ) {
        guard activeProjectID == projectID else { return }
        guard prefetchTask == nil else { return }
        let fps = TimelineTimebase.normalizedFrameRate(frameRate)
        let firstFrame = max(sourceStartFrame, 0)
        let count = min(max(frameCount, 1), 90)
        prefetchTask = Task { [weak self] in
            guard let self else { return }
            if idleDelay > 0 {
                try? await Task.sleep(nanoseconds: idleDelay)
            }
            guard !Task.isCancelled else {
                self.prefetchTask = nil
                return
            }

            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 540, height: 540)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero

            await self.prune(projectID: projectID, mediaID: mediaID, keeping: max(firstFrame - 3, 0)...(firstFrame + count + 3))

            for offset in 0..<count {
                if Task.isCancelled { break }
                let frame = firstFrame + offset
                if await self.image(projectID: projectID, mediaID: mediaID, sourceFrame: frame) != nil { continue }
                do {
                    let time = CMTime(value: Int64(frame), timescale: Int32(fps))
                    let result = try await generator.image(at: time)
                    let image = UIImage(cgImage: result.image)
                    await self.store(image, projectID: projectID, mediaID: mediaID, frame: frame)
                } catch {
                    continue
                }
            }
            self.prefetchTask = nil
        }
    }

    func cachePrecompositionFrame(
        _ image: UIImage,
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        frame: Int,
        cacheVariant: String = "default"
    ) async {
        let variant = normalizedCacheVariant(cacheVariant)
        guard let directory = precompositionDirectory(projectID: projectID, compositionID: compositionID, revision: revision, cacheVariant: variant) else { return }
        let url = directory.appendingPathComponent("\(max(frame, 0)).jpg")
        let saved = await Task.detached(priority: .utility) {
            autoreleasepool {
                guard let data = image.jpegData(compressionQuality: 0.82) else { return false }
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    try data.write(to: url, options: .atomic)
                    return true
                } catch {
                    return false
                }
            }
        }.value
        guard saved else { return }
        let key = precompositionKey(projectID, compositionID, revision, frame, variant: variant)
        memory.setObject(image, forKey: key as NSString, cost: imageCost(image))
        precompositionFrameKeys[key] = (projectID, compositionID, revision, max(frame, 0), variant)
        indexPrecompositionFrame(projectID: projectID, compositionID: compositionID, revision: revision, frame: max(frame, 0), cacheVariant: variant)
        cachedFrameCount += 1
    }

    func cachedPrecompositionFrame(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        frame: Int,
        cacheVariant: String = "default"
    ) -> UIImage? {
        let key = precompositionKey(projectID, compositionID, revision, frame, variant: normalizedCacheVariant(cacheVariant))
        return memory.object(forKey: key as NSString)
    }

    func precompositionFrame(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        frame: Int,
        cacheVariant: String = "default"
    ) async -> UIImage? {
        let signpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.begin, log: Self.performanceLog, name: "PreviewCache.precompositionFrame", signpostID: signpostID, "frame=%d mainThread=%d", frame, Self.isMainThreadForDiagnostics ? 1 : 0)
        defer {
            os_signpost(.end, log: Self.performanceLog, name: "PreviewCache.precompositionFrame", signpostID: signpostID)
        }

        let normalizedFrame = max(frame, 0)
        let variant = normalizedCacheVariant(cacheVariant)
        let key = precompositionKey(projectID, compositionID, revision, normalizedFrame, variant: variant)
        if let image = memory.object(forKey: key as NSString) { return image }
        guard let directory = precompositionDirectory(projectID: projectID, compositionID: compositionID, revision: revision, cacheVariant: variant) else { return nil }
        let url = directory.appendingPathComponent("\(normalizedFrame).jpg")
        let image = await Task.detached(priority: .userInitiated) {
            autoreleasepool {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let cgImage = CGImageSourceCreateImageAtIndex(source, 0, [
                        kCGImageSourceShouldCache: true,
                        kCGImageSourceShouldCacheImmediately: true
                      ] as CFDictionary) else { return nil as UIImage? }
                return UIImage(cgImage: cgImage)
            }
        }.value
        guard let image else { return nil }
        memory.setObject(image, forKey: key as NSString, cost: imageCost(image))
        precompositionFrameKeys[key] = (projectID, compositionID, revision, normalizedFrame, variant)
        indexPrecompositionFrame(projectID: projectID, compositionID: compositionID, revision: revision, frame: normalizedFrame, cacheVariant: variant)
        return image
    }

    func nearestPrecompositionFrame(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        atOrBefore frame: Int,
        maxDistance: Int = 3,
        cacheVariant: String = "default"
    ) async -> (frame: Int, image: UIImage)? {
        let signpostID = OSSignpostID(log: Self.performanceLog)
        os_signpost(.begin, log: Self.performanceLog, name: "PreviewCache.nearestPrecompositionFrame", signpostID: signpostID, "frame=%d mainThread=%d", frame, Self.isMainThreadForDiagnostics ? 1 : 0)
        defer {
            os_signpost(.end, log: Self.performanceLog, name: "PreviewCache.nearestPrecompositionFrame", signpostID: signpostID)
        }

        let variant = normalizedCacheVariant(cacheVariant)
        let indexKey = PrecompositionIndexKey(
            projectID: projectID,
            compositionID: compositionID,
            revision: revision,
            cacheVariant: variant
        )
        if precompositionFrameIndex[indexKey]?.isEmpty != false,
           let directory = precompositionDirectory(
                projectID: projectID,
                compositionID: compositionID,
                revision: revision,
                cacheVariant: variant
           ) {
            let diskFrames = await Task.detached(priority: .utility) {
                let urls = (try? FileManager.default.contentsOfDirectory(
                    at: directory,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )) ?? []
                return urls.compactMap { url -> Int? in
                    guard url.pathExtension.lowercased() == "jpg" else { return nil }
                    return Int(url.deletingPathExtension().lastPathComponent)
                }.sorted()
            }.value
            precompositionFrameIndex[indexKey] = Array(Set(diskFrames)).sorted()
        }

        guard let candidate = nearestIndexedFrame(in: precompositionFrameIndex[indexKey] ?? [], atOrBefore: frame),
              frame >= candidate,
              frame - candidate <= max(maxDistance, 0),
              let image = await precompositionFrame(
                projectID: projectID,
                compositionID: compositionID,
                revision: revision,
                frame: candidate,
                cacheVariant: variant
              ) else { return nil }
        return (candidate, image)
    }

    func cacheCoverage(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        frameCount: Int,
        cacheVariant: String = "default"
    ) async -> [PreviewFrameCacheRange] {
        guard frameCount > 0 else { return [] }
        let variant = normalizedCacheVariant(cacheVariant)
        let indexKey = PrecompositionIndexKey(
            projectID: projectID,
            compositionID: compositionID,
            revision: revision,
            cacheVariant: variant
        )
        let memoryFrames = precompositionFrameKeys.compactMap { key, metadata -> Int? in
            guard metadata.projectID == projectID,
                  metadata.compositionID == compositionID,
                  metadata.revision == revision,
                  metadata.cacheVariant == variant,
                  memory.object(forKey: key as NSString) != nil else { return nil }
            return metadata.frame
        }
        guard let directory = precompositionDirectory(
            projectID: projectID,
            compositionID: compositionID,
            revision: revision,
            cacheVariant: variant
        ) else { return [] }
        let diskFrames = await Task.detached(priority: .utility) {
            let files = (try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
            return files.compactMap { url -> Int? in
                guard url.pathExtension.lowercased() == "jpg" else { return nil }
                return Int(url.deletingPathExtension().lastPathComponent)
            }.filter { $0 >= 0 && $0 < frameCount }
        }.value

        var levels: [Int: PreviewFrameCacheLevel] = [:]
        for frame in diskFrames { levels[frame] = .disk }
        for frame in memoryFrames where frame >= 0 && frame < frameCount {
            levels[frame] = .memory
        }
        let sortedFrames = levels.keys.sorted()
        var ranges: [PreviewFrameCacheRange] = []
        for frame in sortedFrames {
            guard let level = levels[frame] else { continue }
            if let lastIndex = ranges.indices.last,
               ranges[lastIndex].level == level,
               ranges[lastIndex].endFrame == frame {
                ranges[lastIndex].endFrame = frame + 1
            } else {
                ranges.append(PreviewFrameCacheRange(startFrame: frame, endFrame: frame + 1, level: level))
            }
        }
        precompositionFrameIndex[indexKey] = Array(Set((precompositionFrameIndex[indexKey] ?? []) + diskFrames)).sorted()
        return ranges
    }

    private func indexPrecompositionFrame(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        frame: Int,
        cacheVariant: String
    ) {
        let key = PrecompositionIndexKey(
            projectID: projectID,
            compositionID: compositionID,
            revision: revision,
            cacheVariant: cacheVariant
        )
        var frames = precompositionFrameIndex[key] ?? []
        var lower = 0
        var upper = frames.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if frames[middle] < frame { lower = middle + 1 } else { upper = middle }
        }
        if lower == frames.count || frames[lower] != frame {
            frames.insert(frame, at: lower)
            precompositionFrameIndex[key] = frames
        }
    }

    private func nearestIndexedFrame(in frames: [Int], atOrBefore frame: Int) -> Int? {
        var lower = 0
        var upper = frames.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if frames[middle] <= frame { lower = middle + 1 } else { upper = middle }
        }
        guard lower > 0 else { return nil }
        return frames[lower - 1]
    }

    func invalidatePrecomposition(projectID: UUID, compositionID: UUID, keeping revision: Int) {
        let staleKeys = precompositionFrameKeys.compactMap { key, metadata in
            metadata.projectID == projectID && metadata.compositionID == compositionID && metadata.revision != revision ? key : nil
        }
        for key in staleKeys {
            memory.removeObject(forKey: key as NSString)
            precompositionFrameKeys.removeValue(forKey: key)
        }
        precompositionFrameIndex = precompositionFrameIndex.filter {
            $0.key.projectID != projectID || $0.key.compositionID != compositionID || $0.key.revision == revision
        }
        guard let root = cacheRoot(projectID: projectID)?.appendingPathComponent("Precomps/\(compositionID.uuidString)", isDirectory: true) else { return }
        Task.detached(priority: .utility) {
            guard let versions = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
            for version in versions where version.lastPathComponent != "v\(revision)" {
                try? FileManager.default.removeItem(at: version)
            }
        }
    }

    func close(projectID: UUID) {
        prefetchTask?.cancel()
        prefetchTask = nil
        memory.removeAllObjects()
        mediaFrameKeys.removeAll()
        precompositionFrameKeys.removeAll()
        precompositionFrameIndex.removeAll()
        cachedFrameCount = 0
        if let root = cacheRoot(projectID: projectID) {
            Task.detached(priority: .utility) {
                try? FileManager.default.removeItem(at: root)
            }
        }
        activeProjectID = nil
    }

    func cancelPrefetch() {
        prefetchTask?.cancel()
        prefetchTask = nil
    }

    func clearMemory() {
        memory.removeAllObjects()
    }

    func clearAll() async {
        cancelPrefetch()
        memory.removeAllObjects()
        mediaFrameKeys.removeAll()
        precompositionFrameKeys.removeAll()
        precompositionFrameIndex.removeAll()
        cachedFrameCount = 0
        guard let root = try? fileManager.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Aether/TimelineFrames", isDirectory: true) else { return }
        await Task.detached(priority: .utility) {
            try? FileManager.default.removeItem(at: root)
        }.value
    }

    private func store(_ image: UIImage, projectID: UUID, mediaID: UUID, frame: Int) async {
        let key = memoryKey(projectID: projectID, mediaID: mediaID, frame: frame)
        memory.setObject(image, forKey: key as NSString, cost: imageCost(image))
        mediaFrameKeys[key] = (projectID, mediaID, frame)
        guard let url = frameURL(projectID: projectID, mediaID: mediaID, frame: frame) else { return }
        let saved = await Task.detached(priority: .utility) {
            autoreleasepool {
                guard let data = image.jpegData(compressionQuality: 0.80) else { return false }
                do {
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try data.write(to: url, options: .atomic)
                    return true
                } catch {
                    return false
                }
            }
        }.value
        if saved { cachedFrameCount += 1 }
    }

    private static func decodeImage(at url: URL, priority: TaskPriority) async -> UIImage? {
        await Task.detached(priority: priority) {
            autoreleasepool {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let cgImage = CGImageSourceCreateImageAtIndex(source, 0, [
                        kCGImageSourceShouldCache: true,
                        kCGImageSourceShouldCacheImmediately: true
                      ] as CFDictionary) else { return nil as UIImage? }
                return UIImage(cgImage: cgImage)
            }
        }.value
    }

    private func prune(projectID: UUID, mediaID: UUID, keeping range: ClosedRange<Int>) async {
        let staleKeys = mediaFrameKeys.compactMap { key, metadata in
            metadata.projectID == projectID && metadata.mediaID == mediaID && !range.contains(metadata.frame) ? key : nil
        }
        for key in staleKeys {
            memory.removeObject(forKey: key as NSString)
            mediaFrameKeys.removeValue(forKey: key)
        }
        guard let directory = cacheRoot(projectID: projectID)?.appendingPathComponent("Media/\(mediaID.uuidString)", isDirectory: true) else { return }
        let keepRange = range
        await Task.detached(priority: .utility) {
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.pathExtension.lowercased() == "jpg" {
                guard let frame = Int(file.deletingPathExtension().lastPathComponent), !keepRange.contains(frame) else { continue }
                try? FileManager.default.removeItem(at: file)
            }
        }.value
    }

    private func cacheRoot(projectID: UUID) -> URL? {
        guard let caches = try? fileManager.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else { return nil }
        return caches.appendingPathComponent("Aether/TimelineFrames/\(projectID.uuidString)", isDirectory: true)
    }

    private func frameURL(projectID: UUID, mediaID: UUID, frame: Int) -> URL? {
        cacheRoot(projectID: projectID)?
            .appendingPathComponent("Media/\(mediaID.uuidString)", isDirectory: true)
            .appendingPathComponent("\(max(frame, 0)).jpg")
    }

    private func precompositionDirectory(projectID: UUID, compositionID: UUID, revision: Int, cacheVariant: String = "default") -> URL? {
        cacheRoot(projectID: projectID)?
            .appendingPathComponent("Precomps/\(compositionID.uuidString)/v\(max(revision, 0))/\(normalizedCacheVariant(cacheVariant))", isDirectory: true)
    }

    private func normalizedCacheVariant(_ value: String) -> String {
        value.range(of: "^[A-Za-z0-9._-]{1,64}$", options: .regularExpression) == nil ? "default" : value
    }

    private func memoryKey(projectID: UUID, mediaID: UUID, frame: Int) -> String {
        "\(projectID.uuidString)-\(mediaID.uuidString)-\(max(frame, 0))"
    }

    private func precompositionKey(_ projectID: UUID, _ compositionID: UUID, _ revision: Int, _ frame: Int, variant: String = "default") -> String {
        "\(projectID.uuidString)-precomp-\(compositionID.uuidString)-v\(revision)-\(variant)-f\(frame)"
    }

    private func imageCost(_ image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return cgImage.bytesPerRow * cgImage.height
    }
}
