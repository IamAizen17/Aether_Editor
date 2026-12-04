import AVFoundation
import Combine
import Foundation
import UIKit

@MainActor
final class PreviewFrameCache: ObservableObject {
    @Published private(set) var cachedFrameCount = 0

    private let memory = NSCache<NSString, UIImage>()
    private var prefetchTask: Task<Void, Never>?
    private var activeProjectID: UUID?
    private var memoryWarningObserver: NSObjectProtocol?
    private var mediaFrameKeys: [String: (projectID: UUID, mediaID: UUID, frame: Int)] = [:]
    private var precompositionFrameKeys: [String: (projectID: UUID, compositionID: UUID, revision: Int, frame: Int)] = [:]
    private let fileManager = FileManager.default

    init() {
        memory.countLimit = 36
        memory.totalCostLimit = 72 * 1024 * 1024
        memoryWarningObserver = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.memory.removeAllObjects()
                self?.mediaFrameKeys.removeAll()
                self?.precompositionFrameKeys.removeAll()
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

    func image(projectID: UUID, mediaID: UUID, sourceFrame: Int) -> UIImage? {
        let key = memoryKey(projectID: projectID, mediaID: mediaID, frame: sourceFrame)
        if let image = memory.object(forKey: key as NSString) { return image }
        guard let url = frameURL(projectID: projectID, mediaID: mediaID, frame: sourceFrame),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        memory.setObject(image, forKey: key as NSString, cost: imageCost(image))
        mediaFrameKeys[key] = (projectID, mediaID, sourceFrame)
        return image
    }


    func cacheMediaFrame(_ image: UIImage, projectID: UUID, mediaID: UUID, frame: Int) {
        store(image, projectID: projectID, mediaID: mediaID, frame: frame)
    }

    func retainMediaFrames(projectID: UUID, mediaID: UUID, keeping range: ClosedRange<Int>) {
        prune(projectID: projectID, mediaID: mediaID, keeping: range)
    }

    func retainPrecompositionFrames(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        keeping range: ClosedRange<Int>
    ) {
        let staleKeys = precompositionFrameKeys.compactMap { key, metadata in
            metadata.projectID == projectID && metadata.compositionID == compositionID && metadata.revision == revision && !range.contains(metadata.frame) ? key : nil
        }
        for key in staleKeys {
            memory.removeObject(forKey: key as NSString)
            precompositionFrameKeys.removeValue(forKey: key)
        }
        guard let directory = precompositionDirectory(projectID: projectID, compositionID: compositionID, revision: revision),
              let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension.lowercased() == "jpg" {
            guard let frame = Int(file.deletingPathExtension().lastPathComponent), !range.contains(frame) else { continue }
            try? fileManager.removeItem(at: file)
        }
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
            generator.maximumSize = CGSize(width: 1280, height: 1280)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero

            self.prune(projectID: projectID, mediaID: mediaID, keeping: max(firstFrame - 3, 0)...(firstFrame + count + 3))

            for offset in 0..<count {
                if Task.isCancelled { break }
                let frame = firstFrame + offset
                if self.image(projectID: projectID, mediaID: mediaID, sourceFrame: frame) != nil { continue }
                do {
                    let time = CMTime(value: Int64(frame), timescale: Int32(fps))
                    let result = try await generator.image(at: time)
                    let image = UIImage(cgImage: result.image)
                    self.store(image, projectID: projectID, mediaID: mediaID, frame: frame)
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
        frame: Int
    ) {
        guard let directory = precompositionDirectory(projectID: projectID, compositionID: compositionID, revision: revision) else { return }
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(max(frame, 0)).jpg")
        guard let data = image.jpegData(compressionQuality: 0.82) else { return }
        try? data.write(to: url, options: .atomic)
        let key = precompositionKey(projectID, compositionID, revision, frame)
        memory.setObject(image, forKey: key as NSString, cost: imageCost(image))
        precompositionFrameKeys[key] = (projectID, compositionID, revision, max(frame, 0))
        cachedFrameCount += 1
    }

    func cachedPrecompositionFrame(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        frame: Int
    ) -> UIImage? {
        let key = precompositionKey(projectID, compositionID, revision, frame)
        return memory.object(forKey: key as NSString)
    }

    func precompositionFrame(
        projectID: UUID,
        compositionID: UUID,
        revision: Int,
        frame: Int
    ) -> UIImage? {
        let key = precompositionKey(projectID, compositionID, revision, frame)
        if let image = memory.object(forKey: key as NSString) { return image }
        guard let directory = precompositionDirectory(projectID: projectID, compositionID: compositionID, revision: revision) else { return nil }
        let url = directory.appendingPathComponent("\(max(frame, 0)).jpg")
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        memory.setObject(image, forKey: key as NSString, cost: imageCost(image))
        precompositionFrameKeys[key] = (projectID, compositionID, revision, max(frame, 0))
        return image
    }

    func invalidatePrecomposition(projectID: UUID, compositionID: UUID, keeping revision: Int) {
        let staleKeys = precompositionFrameKeys.compactMap { key, metadata in
            metadata.projectID == projectID && metadata.compositionID == compositionID && metadata.revision != revision ? key : nil
        }
        for key in staleKeys {
            memory.removeObject(forKey: key as NSString)
            precompositionFrameKeys.removeValue(forKey: key)
        }
        guard let root = cacheRoot(projectID: projectID)?.appendingPathComponent("Precomps/\(compositionID.uuidString)", isDirectory: true),
              let versions = try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        for version in versions where version.lastPathComponent != "v\(revision)" {
            try? fileManager.removeItem(at: version)
        }
    }

    func close(projectID: UUID) {
        prefetchTask?.cancel()
        prefetchTask = nil
        memory.removeAllObjects()
        mediaFrameKeys.removeAll()
        precompositionFrameKeys.removeAll()
        cachedFrameCount = 0
        if let root = cacheRoot(projectID: projectID) {
            try? fileManager.removeItem(at: root)
        }
        activeProjectID = nil
    }

    func cancelPrefetch() {
        prefetchTask?.cancel()
        prefetchTask = nil
    }

    func clearAll() {
        cancelPrefetch()
        memory.removeAllObjects()
        mediaFrameKeys.removeAll()
        precompositionFrameKeys.removeAll()
        cachedFrameCount = 0
        if let root = try? fileManager.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Aether/TimelineFrames", isDirectory: true) {
            try? fileManager.removeItem(at: root)
        }
    }

    private func store(_ image: UIImage, projectID: UUID, mediaID: UUID, frame: Int) {
        let key = memoryKey(projectID: projectID, mediaID: mediaID, frame: frame)
        memory.setObject(image, forKey: key as NSString, cost: imageCost(image))
        mediaFrameKeys[key] = (projectID, mediaID, frame)
        guard let url = frameURL(projectID: projectID, mediaID: mediaID, frame: frame),
              let data = image.jpegData(compressionQuality: 0.80) else { return }
        try? fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        cachedFrameCount += 1
    }

    private func prune(projectID: UUID, mediaID: UUID, keeping range: ClosedRange<Int>) {
        let staleKeys = mediaFrameKeys.compactMap { key, metadata in
            metadata.projectID == projectID && metadata.mediaID == mediaID && !range.contains(metadata.frame) ? key : nil
        }
        for key in staleKeys {
            memory.removeObject(forKey: key as NSString)
            mediaFrameKeys.removeValue(forKey: key)
        }
        guard let directory = cacheRoot(projectID: projectID)?.appendingPathComponent("Media/\(mediaID.uuidString)", isDirectory: true),
              let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension.lowercased() == "jpg" {
            guard let frame = Int(file.deletingPathExtension().lastPathComponent), !range.contains(frame) else { continue }
            try? fileManager.removeItem(at: file)
        }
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

    private func precompositionDirectory(projectID: UUID, compositionID: UUID, revision: Int) -> URL? {
        cacheRoot(projectID: projectID)?
            .appendingPathComponent("Precomps/\(compositionID.uuidString)/v\(max(revision, 0))", isDirectory: true)
    }

    private func memoryKey(projectID: UUID, mediaID: UUID, frame: Int) -> String {
        "\(projectID.uuidString)-\(mediaID.uuidString)-\(max(frame, 0))"
    }

    private func precompositionKey(_ projectID: UUID, _ compositionID: UUID, _ revision: Int, _ frame: Int) -> String {
        "\(projectID.uuidString)-precomp-\(compositionID.uuidString)-v\(revision)-f\(frame)"
    }

    private func imageCost(_ image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return cgImage.bytesPerRow * cgImage.height
    }
}
