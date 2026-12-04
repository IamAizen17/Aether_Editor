import CryptoKit
import Foundation
import Security

enum ProjectPackageError: LocalizedError {
    case invalidPassword
    case invalidFile
    case unsupportedVersion
    case authenticationFailed
    case invalidMediaPath
    case missingMedia
    case packageTooLarge

    var errorDescription: String? {
        switch self {
        case .invalidPassword: return "Use a password with at least 8 characters."
        case .invalidFile: return "This is not a valid encrypted Aether project file."
        case .unsupportedVersion: return "This Aether project file uses an unsupported format version."
        case .authenticationFailed: return "The password is incorrect or the project file has been modified."
        case .invalidMediaPath: return "The project contains an unsafe media path."
        case .missingMedia: return "The package is missing one or more media files."
        case .packageTooLarge: return "The project package exceeds the supported size limit."
        }
    }
}

struct ProjectPackageMedia: Codable {
    let relativePath: String
    let data: Data
}

struct DecodedProjectPackage {
    let project: EditorProject
    let mediaFiles: [ProjectPackageMedia]
}

enum ProjectPackageService {
    private static let magic = Data("AETHERPJF".utf8)
    private static let version: UInt8 = 1
    private static let saltLength = 16
    private static let maximumPackageSize = 1_500 * 1_024 * 1_024
    private static let iterations = 200_000

    static func encode(
        project: EditorProject,
        includeMedia: Bool,
        mediaFiles: [ProjectPackageMedia],
        password: String
    ) throws -> Data {
        guard password.count >= 8 else { throw ProjectPackageError.invalidPassword }
        var packagedProject = project
        let packagedMedia: [ProjectPackageMedia]

        if includeMedia {
            let available = Dictionary(uniqueKeysWithValues: mediaFiles.map { ($0.relativePath, $0) })
            for asset in packagedProject.media where available[asset.relativePath] == nil {
                throw ProjectPackageError.missingMedia
            }
            packagedMedia = mediaFiles
            for item in packagedMedia {
                guard isSafeMediaPath(item.relativePath) else { throw ProjectPackageError.invalidMediaPath }
            }
        } else {
            packagedProject.media.removeAll()
            packagedProject.clips.removeAll()
            for index in packagedProject.compositions.indices {
                packagedProject.compositions[index].layers.removeAll { $0.source == .media }
            }
            packagedMedia = []
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let plaintext = try encoder.encode(PackagePayload(schemaVersion: 1, project: packagedProject, mediaFiles: packagedMedia))
        guard plaintext.count <= maximumPackageSize else { throw ProjectPackageError.packageTooLarge }

        var salt = Data(count: saltLength)
        let randomStatus = salt.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, saltLength, buffer.baseAddress!)
        }
        guard randomStatus == errSecSuccess else { throw ProjectPackageError.invalidFile }

        let header = magic + Data([version]) + salt
        let key = SymmetricKey(data: deriveKey(password: password, salt: salt))
        let sealed = try AES.GCM.seal(plaintext, using: key, authenticating: header)
        guard let combined = sealed.combined else { throw ProjectPackageError.invalidFile }
        let result = header + combined
        guard result.count <= maximumPackageSize else { throw ProjectPackageError.packageTooLarge }
        return result
    }

    static func decode(_ data: Data, password: String) throws -> DecodedProjectPackage {
        guard password.count >= 8 else { throw ProjectPackageError.invalidPassword }
        guard data.count >= magic.count + 1 + saltLength + 28,
              data.count <= maximumPackageSize,
              data.prefix(magic.count) == magic else {
            throw ProjectPackageError.invalidFile
        }
        let versionOffset = magic.count
        guard data[versionOffset] == version else { throw ProjectPackageError.unsupportedVersion }
        let saltStart = versionOffset + 1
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
        return DecodedProjectPackage(project: payload.project, mediaFiles: payload.mediaFiles)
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
