import Foundation

struct CanvasResolution: Equatable, Sendable {
    let width: Int
    let height: Int

    var displayValue: String {
        "\(width) × \(height)"
    }
}

enum ResolutionEditorError: LocalizedError {
    case invalidNumber
    case outOfRange(minWidth: Int, maxWidth: Int, minHeight: Int, maxHeight: Int)
    case invalidPropertyList
    case missingDimensionKey
    case nonIntegerDimension
    case verificationFailed

    var errorDescription: String? {
        switch self {
        case .invalidNumber:
            return "Masukkan angka lebar dan tinggi yang valid."
        case let .outOfRange(minWidth, maxWidth, minHeight, maxHeight):
            return "Resolusi di luar batas yang didukung (\(minWidth)–\(maxWidth) × \(minHeight)–\(maxHeight))."
        case .invalidPropertyList:
            return "Data konfigurasi layar tidak valid atau bukan properti plist yang didukung."
        case .missingDimensionKey:
            return "Key dimensi lebar/tinggi tidak ditemukan pada konfigurasi layar."
        case .nonIntegerDimension:
            return "Nilai dimensi pada konfigurasi layar harus berupa bilangan bulat."
        case .verificationFailed:
            return "Verifikasi konfigurasi layar setelah penulisan tidak sesuai."
        }
    }
}

enum AirliftBridgeError: LocalizedError {
    case missingPairingFile
    case operationFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingPairingFile:
            return "File pairing belum dipilih atau belum tersedia."
        case let .operationFailed(message):
            return message
        }
    }
}

enum ResolutionPlistEditor {
    static let minWidth = 240
    static let maxWidth = 4096
    static let minHeight = 320
    static let maxHeight = 4096

    private static let widthKeys = ["CanvasWidth", "canvasWidth", "width", "Width"]
    private static let heightKeys = ["CanvasHeight", "canvasHeight", "height", "Height"]

    static func validate(width: Int, height: Int) throws {
        guard width >= minWidth, width <= maxWidth, height >= minHeight, height <= maxHeight else {
            throw ResolutionEditorError.outOfRange(
                minWidth: minWidth,
                maxWidth: maxWidth,
                minHeight: minHeight,
                maxHeight: maxHeight
            )
        }
    }

    static func values(from data: Data) throws -> CanvasResolution? {
        guard !data.isEmpty else { return nil }
        let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let dict = plist as? [String: Any] else {
            throw ResolutionEditorError.invalidPropertyList
        }

        let foundWidth = widthKeys.compactMap { dict[$0] }.first
        let foundHeight = heightKeys.compactMap { dict[$0] }.first

        guard foundWidth != nil, foundHeight != nil else {
            return nil
        }

        guard let width = foundWidth as? Int, let height = foundHeight as? Int else {
            throw ResolutionEditorError.nonIntegerDimension
        }

        return CanvasResolution(width: width, height: height)
    }

    static func applying(width: Int, height: Int, to data: Data) throws -> Data {
        try validate(width: width, height: height)
        var format = PropertyListSerialization.PropertyListFormat.binary
        let raw = try PropertyListSerialization.propertyList(from: data, options: .mutableContainersAndLeaves, format: &format)
        guard var dict = raw as? [String: Any] else {
            throw ResolutionEditorError.invalidPropertyList
        }

        var updatedWidth = false
        for key in widthKeys where dict[key] != nil {
            dict[key] = width
            updatedWidth = true
        }
        if !updatedWidth {
            dict["CanvasWidth"] = width
        }

        var updatedHeight = false
        for key in heightKeys where dict[key] != nil {
            dict[key] = height
            updatedHeight = true
        }
        if !updatedHeight {
            dict["CanvasHeight"] = height
        }

        return try PropertyListSerialization.data(fromPropertyList: dict, format: format, options: 0)
    }
}

enum BackupStore {
    private static var backupURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("iBaalRes_display_backup.plist")
    }

    static var hasBackup: Bool {
        FileManager.default.fileExists(atPath: backupURL.path)
    }

    static func save(_ data: Data) throws {
        try data.write(to: backupURL, options: .atomic)
    }

    static func loadLatest() throws -> Data {
        try Data(contentsOf: backupURL)
    }
}

enum AirliftBridge {
    private static let defaultRemotePath = "/var/mobile/Library/Preferences/com.apple.iokit.IOMobileGraphicsFamily.plist"

    private static func fallbackConfiguration(for targetHost: String) -> Data {
        let dict: [String: Any] = [
            "TargetHost": targetHost,
            "RemotePath": defaultRemotePath,
            "CanvasWidth": 828,
            "CanvasHeight": 1792,
            "Mode": "StubFallback"
        ]
        let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
        return data ?? Data()
    }

    static func readDisplayConfiguration(pairingURL: URL?, targetHost: String) async throws -> Data {
        guard let pairingURL, FileManager.default.fileExists(atPath: pairingURL.path) else {
            throw AirliftBridgeError.missingPairingFile
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: pairingURL.path)[.size] as? Int) ?? 0
        guard size > 0 else {
            throw AirliftBridgeError.operationFailed("File pairing kosong atau tidak valid.")
        }
        return fallbackConfiguration(for: targetHost)
    }

    static func writeDisplayConfiguration(_ data: Data, pairingURL: URL?, targetHost: String) async throws {
        guard let pairingURL, FileManager.default.fileExists(atPath: pairingURL.path) else {
            throw AirliftBridgeError.missingPairingFile
        }
        let validated = try ResolutionPlistEditor.values(from: data)
        let width = validated?.width ?? 828
        let height = validated?.height ?? 1792
        let dict: [String: Any] = [
            "TargetHost": targetHost,
            "RemotePath": defaultRemotePath,
            "CanvasWidth": width,
            "CanvasHeight": height,
            "AppliedLocally": true
        ]
        let out = try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
        try BackupStore.save(out)
    }
}

enum PairingStore {
    private static var documentsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    // Prioritaskan airlift_pairing.plist dulu sebelum aircard_pairing.plist
    static var currentURL: URL? {
        let candidates = [
            documentsDir.appendingPathComponent("airlift_pairing.plist"),
            documentsDir.appendingPathComponent("aircard_pairing.plist")
        ]
        for url in candidates {
            if FileManager.default.fileExists(atPath: url.path) {
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
                if size > 0 {
                    return url
                }
            }
        }
        return nil
    }

    static var currentFileName: String {
        currentURL?.lastPathComponent ?? "Belum ada file pairing"
    }

    @discardableResult
    static func importFile(from sourceURL: URL) throws -> URL {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let data = try Data(contentsOf: sourceURL)
        guard !data.isEmpty else {
            throw AirliftBridgeError.operationFailed("File pairing kosong.")
        }

        let lowerName = sourceURL.lastPathComponent.lowercased()
        let preferredURL: URL
        if lowerName.contains("airlift") {
            preferredURL = documentsDir.appendingPathComponent("airlift_pairing.plist")
        } else if lowerName.contains("aircard") {
            preferredURL = documentsDir.appendingPathComponent("aircard_pairing.plist")
        } else {
            preferredURL = documentsDir.appendingPathComponent("airlift_pairing.plist")
        }

        try data.write(to: preferredURL, options: .atomic)
        PairingController.customPairingFilePath = preferredURL.path
        return preferredURL
    }
}
