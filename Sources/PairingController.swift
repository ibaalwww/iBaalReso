import Foundation
import Combine

/// Controller untuk alur pairing perangkat pada iBaal Res.
@MainActor
final class PairingController: ObservableObject {

    static let shared = PairingController()

    private let hostName = "iBaal Res"
    private let hostModel = "Mac17,7"
    private let bindAddress = "0.0.0.0"

    private var netService: NetService?
    private let localNetwork = LocalNetworkAuthorization()
    private let keepAlive = KeepAlive()

    @Published private(set) var running = false
    @Published var pairingStatus: String = "idle"
    @Published var pairingPIN: String? = nil

    static var customPairingFilePath: String? = nil

    private static let altIRKKey = "aircardPairingHostAltIRK"
    private static var storedAltIRK: String {
        get { UserDefaults.standard.string(forKey: altIRKKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: altIRKKey) }
    }

    private var pairContinuation: CheckedContinuation<String, Error>?

    enum PairingError: LocalizedError {
        case busy
        case localNetworkDenied
        case zeroBytes
        case unavailable(String)
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .busy:
                return "Pairing sedang berlangsung."
            case .localNetworkDenied:
                return "Izin jaringan lokal mati. Aktifkan di Pengaturan › iBaal Res › Jaringan Lokal."
            case .zeroBytes:
                return "File pairing kosong. Setujui permintaan pairing lalu coba lagi."
            case let .unavailable(msg):
                return msg
            case let .failed(msg):
                return msg
            }
        }
    }

    @discardableResult
    static func syncCanonicalPairingFile(from sourcePath: String) -> String {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let airliftURL = dir.appendingPathComponent("airlift_pairing.plist")
        let aircardURL = dir.appendingPathComponent("aircard_pairing.plist")

        if let data = try? Data(contentsOf: URL(fileURLWithPath: sourcePath)), !data.isEmpty {
            let lower = URL(fileURLWithPath: sourcePath).lastPathComponent.lowercased()
            let targetURL = lower.contains("aircard") ? aircardURL : airliftURL
            if sourcePath != targetURL.path {
                try? data.write(to: targetURL, options: .atomic)
            }
            customPairingFilePath = targetURL.path
            return targetURL.path
        }
        return sourcePath
    }

    static func deleteStoredPairingCredentials() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let airliftURL = dir.appendingPathComponent("airlift_pairing.plist")
        let aircardURL = dir.appendingPathComponent("aircard_pairing.plist")
        try? FileManager.default.removeItem(at: airliftURL)
        try? FileManager.default.removeItem(at: aircardURL)
        if let custom = customPairingFilePath {
            if custom != airliftURL.path && custom != aircardURL.path {
                try? FileManager.default.removeItem(atPath: custom)
            }
            customPairingFilePath = nil
        }
        storedAltIRK = ""
    }

    static func pairingFilePath() -> String {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let airliftPath = dir.appendingPathComponent("airlift_pairing.plist").path
        let aircardPath = dir.appendingPathComponent("aircard_pairing.plist").path

        if let custom = customPairingFilePath, FileManager.default.fileExists(atPath: custom) {
            let size = (try? FileManager.default.attributesOfItem(atPath: custom)[.size] as? Int) ?? 0
            if size > 0 { return custom }
        }

        if FileManager.default.fileExists(atPath: airliftPath) {
            let size = (try? FileManager.default.attributesOfItem(atPath: airliftPath)[.size] as? Int) ?? 0
            if size > 0 { return airliftPath }
        }

        if FileManager.default.fileExists(atPath: aircardPath) {
            let size = (try? FileManager.default.attributesOfItem(atPath: aircardPath)[.size] as? Int) ?? 0
            if size > 0 { return aircardPath }
        }

        return airliftPath
    }

    func startAndWait() async throws -> String {
        if running {
            softCancel()
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return try await withCheckedThrowingContinuation { cont in
            pairContinuation = cont
            start()
        }
    }

    func softCancel() {
        stopAdvertising()
        keepAlive.stopAll()
        running = false
        pairingPIN = nil
        pairingStatus = "Dibatalkan"
        resolve(.failure(CancellationError()))
    }

    private func resolve(_ result: Result<String, Error>) {
        guard let cont = pairContinuation else { return }
        pairContinuation = nil
        cont.resume(with: result)
    }

    func start() {
        stopAdvertising()
        keepAlive.stopAll()
        running = true
        pairingPIN = nil
        pairingStatus = "Menyiapkan host lokal…"

        Task {
            _ = await localNetwork.request()
            guard running else { return }

            keepAlive.startAudio()
            let existingPath = Self.pairingFilePath()
            let size = (try? FileManager.default.attributesOfItem(atPath: existingPath)[.size] as? Int) ?? 0
            if size > 0 {
                let canonical = Self.syncCanonicalPairingFile(from: existingPath)
                pairingStatus = "Siap: \(URL(fileURLWithPath: canonical).lastPathComponent)"
                running = false
                resolve(.success(canonical))
            } else {
                pairingStatus = "Gunakan Impor File untuk memilih file pairing (AirliftFFI tidak disertakan di build ini)."
                running = false
                resolve(.failure(PairingError.unavailable("Pairing langsung perangkat tidak tersedia tanpa modul AirliftFFI. Gunakan tombol Impor File.")))
            }
        }
    }

    private func stopAdvertising() {
        netService?.stop()
        netService = nil
    }
}
