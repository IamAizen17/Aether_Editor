import Compression
import CryptoKit
import Foundation

enum ProjectPackageError: LocalizedError, Equatable {
    case invalidPassword
    case legacyPasswordRequired
    case invalidFile
    case unsupportedVersion
    case authenticationFailed
    case invalidMediaPath
    case missingMedia
    case packageTooLarge

    var errorDescription: String? {
        switch self {
        case .invalidPassword: return "The legacy project password is invalid."
        case .legacyPasswordRequired: return "This is a legacy password-protected project. Enter its original password to import it."
        case .invalidFile: return "This is not a valid Aether project file or its encoded data is damaged."
        case .unsupportedVersion: return "This Aether project file uses an unsupported format version."
        case .authenticationFailed: return "The legacy password is incorrect or the project file has been modified."
        case .invalidMediaPath: return "The project contains an unsafe media path."
        case .missingMedia: return "The package is missing one or more media files."
        case .packageTooLarge: return "The project package exceeds the supported size limit."
        }
    }
}

struct ProjectPackageMedia: Codable {
    let relativePath: String
    private let inlineData: Data?
    private let sourceURL: URL?

    init(relativePath: String, data: Data) {
        self.relativePath = relativePath
        inlineData = data
        sourceURL = nil
    }

    init(relativePath: String, sourceURL: URL) {
        self.relativePath = relativePath
        inlineData = nil
        self.sourceURL = sourceURL
    }

    func loadData() throws -> Data {
        if let inlineData { return inlineData }
        guard let sourceURL else { throw ProjectPackageError.invalidFile }
        return try Data(contentsOf: sourceURL, options: .mappedIfSafe)
    }

    private enum CodingKeys: String, CodingKey {
        case relativePath, data
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        relativePath = try values.decode(String.self, forKey: .relativePath)
        inlineData = try values.decode(Data.self, forKey: .data)
        sourceURL = nil
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(relativePath, forKey: .relativePath)
        try values.encode(loadData(), forKey: .data)
    }
}

struct DecodedProjectPackage {
    let project: EditorProject
    let mediaFiles: [ProjectPackageMedia]
}

enum ProjectPackageService {
    private static let magic = Data("AETHERPJF".utf8)
    private static let legacyVersion: UInt8 = 1
    private static let currentVersion: UInt8 = 2
    private static let saltLength = 16
    private static let checksumLength = 32
    private static let headerLength = magic.count + 1 + 8 + checksumLength
    private static let maximumPackageSize = 1_500 * 1_024 * 1_024
    private static let iterations = 200_000

    static func encode(
        project: EditorProject,
        includeMedia: Bool,
        mediaFiles: [ProjectPackageMedia]
    ) throws -> Data {
        let payload = try makePayload(project: project, includeMedia: includeMedia, mediaFiles: mediaFiles)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let uncompressed = try encoder.encode(payload)
        guard uncompressed.count <= maximumPackageSize else { throw ProjectPackageError.packageTooLarge }

        let compressed = try compress(uncompressed)
        let checksum = Data(SHA256.hash(data: compressed))
        var header = magic
        header.append(currentVersion)
        var originalLength = UInt64(uncompressed.count).bigEndian
        withUnsafeBytes(of: &originalLength) { header.append(contentsOf: $0) }
        header.append(checksum)
        header.append(compressed.base64EncodedData())

        guard header.count <= maximumPackageSize else { throw ProjectPackageError.packageTooLarge }
        return header
    }

    static func decode(_ data: Data, password: String? = nil) throws -> DecodedProjectPackage {
        guard data.count >= magic.count + 1,
              data.count <= maximumPackageSize,
              data.prefix(magic.count) == magic else {
            throw ProjectPackageError.invalidFile
        }

        switch data[magic.count] {
        case currentVersion:
            return try decodeEncoded(data)
        case legacyVersion:
            guard let password else { throw ProjectPackageError.legacyPasswordRequired }
            return try decodeLegacy(data, password: password)
        default:
            throw ProjectPackageError.unsupportedVersion
        }
    }

    static func requiresLegacyPassword(_ data: Data) -> Bool {
        data.count > magic.count && data.prefix(magic.count) == magic && data[magic.count] == legacyVersion
    }

    private static func makePayload(
        project: EditorProject,
        includeMedia: Bool,
        mediaFiles: [ProjectPackageMedia]
    ) throws -> PackagePayload {
        var packagedProject = project
        for index in packagedProject.media.indices { packagedProject.media[index].previewProxyPath = nil }
        let packagedMedia: [ProjectPackageMedia]

        if includeMedia {
            var available = Set<String>()
            for item in mediaFiles {
                guard isSafeMediaPath(item.relativePath), available.insert(item.relativePath).inserted else {
                    throw ProjectPackageError.invalidMediaPath
                }
            }
            for asset in packagedProject.media where !available.contains(asset.relativePath) {
                throw ProjectPackageError.missingMedia
            }
            packagedMedia = mediaFiles
        } else {
            packagedProject.media.removeAll()
            packagedProject.clips.removeAll()
            for index in packagedProject.compositions.indices {
                packagedProject.compositions[index].layers.removeAll { $0.source == .media }
            }
            packagedMedia = []
        }
        return PackagePayload(schemaVersion: 1, project: packagedProject, mediaFiles: packagedMedia)
    }

    private static func decodeEncoded(_ data: Data) throws -> DecodedProjectPackage {
        guard data.count > headerLength else { throw ProjectPackageError.invalidFile }
        let originalLength = data[magic.count + 1..<(magic.count + 9)].reduce(UInt64(0)) {
            ($0 << 8) | UInt64($1)
        }
        guard originalLength > 0, originalLength <= UInt64(maximumPackageSize) else {
            throw ProjectPackageError.packageTooLarge
        }

        let checksumStart = magic.count + 9
        let checksumEnd = checksumStart + checksumLength
        let expectedChecksum = data.subdata(in: checksumStart..<checksumEnd)
        let encodedPayload = data.subdata(in: checksumEnd..<data.count)
        guard let compressed = Data(base64Encoded: encodedPayload, options: []),
              Data(SHA256.hash(data: compressed)) == expectedChecksum else {
            throw ProjectPackageError.invalidFile
        }

        let uncompressed = try decompress(compressed, expectedSize: Int(originalLength))
        let decoder = PropertyListDecoder()
        let payload: PackagePayload
        do {
            payload = try decoder.decode(PackagePayload.self, from: uncompressed)
        } catch {
            throw ProjectPackageError.invalidFile
        }
        return try validatePayload(payload)
    }

    private static func decodeLegacy(_ data: Data, password: String) throws -> DecodedProjectPackage {
        guard password.count >= 8 else { throw ProjectPackageError.invalidPassword }
        guard data.count >= magic.count + 1 + saltLength + 28 else {
            throw ProjectPackageError.invalidFile
        }
        let saltStart = magic.count + 1
        let saltEnd = saltStart + saltLength
        let salt = data.subdata(in: saltStart..<saltEnd)
        let header = data.subdata(in: 0..<saltEnd)
        let combined = data.subdata(in: saltEnd..<data.count)
        let key = SymmetricKey(data: deriveKey(password: password, salt: salt))
        let plaintext: Data
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            plaintext = try AES.GCM.open(box, using: key, authenticating: header)
        } catch {
            throw ProjectPackageError.authenticationFailed
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload: PackagePayload
        do {
            payload = try decoder.decode(PackagePayload.self, from: plaintext)
        } catch {
            throw ProjectPackageError.invalidFile
        }
        return try validatePayload(payload)
    }

    private static func validatePayload(_ payload: PackagePayload) throws -> DecodedProjectPackage {
        guard payload.schemaVersion == 1 else { throw ProjectPackageError.unsupportedVersion }
        var seenPaths = Set<String>()
        for item in payload.mediaFiles {
            guard isSafeMediaPath(item.relativePath), seenPaths.insert(item.relativePath).inserted else {
                throw ProjectPackageError.invalidMediaPath
            }
        }
        let packagedPaths = Set(seenPaths)
        guard payload.project.media.allSatisfy({ packagedPaths.contains($0.relativePath) }) else {
            throw ProjectPackageError.missingMedia
        }
        var importedProject = payload.project
        for index in importedProject.media.indices { importedProject.media[index].previewProxyPath = nil }
        return DecodedProjectPackage(project: importedProject, mediaFiles: payload.mediaFiles)
    }

    private static func compress(_ data: Data) throws -> Data {
        let (expandedCapacity, overflow) = data.count.addingReportingOverflow(max(data.count / 8, 65_536))
        guard !overflow, expandedCapacity <= maximumPackageSize else {
            throw ProjectPackageError.packageTooLarge
        }
        var destination = [UInt8](repeating: 0, count: expandedCapacity)
        let encodedCount = destination.withUnsafeMutableBufferPointer { destinationBuffer in
            data.withUnsafeBytes { sourceBuffer in
                compression_encode_buffer(
                    destinationBuffer.baseAddress!,
                    destinationBuffer.count,
                    sourceBuffer.bindMemory(to: UInt8.self).baseAddress!,
                    sourceBuffer.count,
                    nil,
                    COMPRESSION_LZFSE
                )
            }
        }
        guard encodedCount > 0 else { throw ProjectPackageError.invalidFile }
        return Data(destination.prefix(encodedCount))
    }

    private static func decompress(_ data: Data, expectedSize: Int) throws -> Data {
        guard expectedSize > 0, expectedSize <= maximumPackageSize else {
            throw ProjectPackageError.packageTooLarge
        }
        var destination = [UInt8](repeating: 0, count: expectedSize)
        let decodedCount = destination.withUnsafeMutableBufferPointer { destinationBuffer in
            data.withUnsafeBytes { sourceBuffer in
                compression_decode_buffer(
                    destinationBuffer.baseAddress!,
                    destinationBuffer.count,
                    sourceBuffer.bindMemory(to: UInt8.self).baseAddress!,
                    sourceBuffer.count,
                    nil,
                    COMPRESSION_LZFSE
                )
            }
        }
        guard decodedCount == expectedSize else { throw ProjectPackageError.invalidFile }
        return Data(destination)
    }

    private static func deriveKey(password: String, salt: Data) -> Data {
        let inputKey = SymmetricKey(data: Data(password.utf8))
        var block = salt
        block.append(contentsOf: [0, 0, 0, 1])
        var u = Data(HMAC<SHA256>.authenticationCode(for: block, using: inputKey))
        var result = u
        if iterations > 1 {
            for _ in 1..<iterations {
                u = Data(HMAC<SHA256>.authenticationCode(for: u, using: inputKey))
                for index in result.indices {
                    result[index] ^= u[index]
                }
            }
        }
        return result
    }

    private static func isSafeMediaPath(_ path: String) -> Bool {
        guard path.hasPrefix("Media/"), !path.contains("\\"), !path.contains("\0") else { return false }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        return components.count >= 2 && components.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }
}

private struct PackagePayload: Codable {
    let schemaVersion: Int
    let project: EditorProject
    let mediaFiles: [ProjectPackageMedia]
}
