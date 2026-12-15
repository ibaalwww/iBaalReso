import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @StateObject private var pairingController = PairingController.shared
    @AppStorage("hasShowniBaalInstructions") private var hasShownInstructions = false
    @AppStorage("iBaalResLanguage") private var selectedLanguage = "id"
    @AppStorage("pendingSpringBoardRespring") private var restartRequired = false

    @State private var pairingName = PairingStore.currentFileName
    @State private var widthText = ""
    @State private var heightText = ""
    @State private var currentResolution = "—"

    @AppStorage("airliftTargetHost") private var targetHost = "10.7.0.1"
    @State private var airliftStatus = "Belum diverifikasi"
    @State private var isReading = false
    @State private var isApplying = false
    @State private var isRestoring = false
    @State private var importingPairing = false
    @State private var showingPresets = false
    @State private var showingInstructions = false
    @State private var confirmingRespring = false
    @State private var showingError = false
    @State private var errorTitle = "iBaal Res"
    @State private var errorMessage = ""
    @State private var statusMessage = ""
    @State private var hasError = false
    @State private var hasReadDevice = false

    private let accentGradient = LinearGradient(
        colors: [
            Color(red: 0.22, green: 0.36, blue: 0.98),
            Color(red: 0.58, green: 0.24, blue: 0.96)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    private let cardSurface = LinearGradient(
        colors: [
            Color(red: 0.10, green: 0.11, blue: 0.24),
            Color(red: 0.15, green: 0.09, blue: 0.26)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    private var selectedResolution: CanvasResolution? {
        guard let width = Int(widthText), let height = Int(heightText) else { return nil }
        return CanvasResolution(width: width, height: height)
    }

    private var canStartAirlift: Bool {
        PairingStore.currentURL != nil && !isBusy
    }

    private var isBusy: Bool {
        isReading || isApplying || isRestoring || pairingController.running
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    pairingCard
                    resolutionCard
                    if BackupStore.hasBackup {
                        backupCard
                    }
                    if !statusMessage.isEmpty {
                        statusCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 96)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.06, blue: 0.14),
                        Color(red: 0.09, green: 0.06, blue: 0.18),
                        Color(red: 0.05, green: 0.05, blue: 0.12)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            )
            .safeAreaInset(edge: .bottom, spacing: 0) {
                respringBar
            }
            .navigationTitle("iBaal Res")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color(red: 0.07, green: 0.07, blue: 0.16).opacity(0.9), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    liquidToolbarButton(systemName: "info.circle", label: "Panduan") {
                        showingInstructions = true
                    }
                    .disabled(isBusy)
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Selesai") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    liquidToolbarButton(
                        systemName: "arrow.triangle.2.circlepath",
                        label: isReading ? "Membaca resolusi perangkat" : "Baca resolusi perangkat",
                        tintColor: hasReadDevice ? Color.cyan : Color.purple.opacity(0.95)
                    ) {
                        Task { await readCurrent() }
                    }
                    .disabled(!canStartAirlift)
                }
            }
        }
        .tint(.indigo)
        .preferredColorScheme(.dark)
        .statusBarHidden(UIDevice.current.userInterfaceIdiom == .phone)
        .persistentSystemOverlays(UIDevice.current.userInterfaceIdiom == .phone ? .hidden : .automatic)
        .fileImporter(
            isPresented: $importingPairing,
            allowedContentTypes: [.data, .propertyList],
            allowsMultipleSelection: false
        ) { result in
            importPairing(result)
        }
        .fullScreenCover(isPresented: $showingPresets) {
            PresetPickerView { preset in
                widthText = String(preset.resolution.width)
                heightText = String(preset.resolution.height)
            }
            .tint(.indigo)
            .preferredColorScheme(.dark)
        }
        .alert(errorTitle, isPresented: $showingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .confirmationDialog(
            "Respring SpringBoard?",
            isPresented: $confirmingRespring,
            titleVisibility: .visible
        ) {
            Button("Respring Sekarang", role: .destructive) {
                runRespring()
            }
            Button("Batal", role: .cancel) {}
        } message: {
            Text("Gunakan setelah menyimpan resolusi baru dan me-restart perangkat jika diperlukan.")
        }
        .overlay {
            if showingInstructions {
                firstLaunchNotice
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .task {
            if selectedLanguage.isEmpty {
                selectedLanguage = "id"
            }
            if !hasShownInstructions {
                showingInstructions = true
            }
        }
        .onChange(of: pairingName) { _, _ in
            hasReadDevice = false
            widthText = ""
            heightText = ""
            currentResolution = "—"
            airliftStatus = "Belum diverifikasi"
        }
    }

    // MARK: - Kartu & UI

    private var headerCard: some View {
        HStack(spacing: 14) {
            Image("Mascot")
                .resizable()
                .scaledToFill()
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(accentGradient, lineWidth: 1.5)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text("iBaal Res")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text("Pengubah Resolusi Layar iOS")
                    .font(.subheadline)
                    .foregroundStyle(Color.purple.opacity(0.88))
            }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardDecoration)
    }

    private var pairingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Label("File Pairing", systemImage: "doc.text")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                Text(pairingName)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: 12) {
                Button {
                    importingPairing = true
                } label: {
                    Label("Impor File", systemImage: "folder")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundStyle(.white)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Color.purple.opacity(0.35), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)
                .disabled(isBusy)

                Button {
                    Task { await pairTargetDevice() }
                } label: {
                    HStack(spacing: 6) {
                        if pairingController.running {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "link")
                        }
                        Text(pairingController.running ? "Pairing…" : "Pair")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundStyle(.white)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(accentGradient)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
            }

            if pairingController.running {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.purple)
                        Text(pairingController.pairingStatus)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    Text("Di perangkat: Pengaturan → Privasi & Keamanan → Mode Pengembang → Pair dengan iBaal Res")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.65))

                    if let pin = pairingController.pairingPIN {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("KODE VERIFIKASI")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.purple.opacity(0.9))

                            HStack {
                                Text(pin)
                                    .font(.system(size: 34, weight: .bold, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = pin
                                } label: {
                                    Label("Salin", systemImage: "doc.on.doc")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color(red: 0.55, green: 0.65, blue: 1.0))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.35))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Color.purple.opacity(0.3), lineWidth: 1)
                                )
                        )
                    }

                    Button(role: .destructive) {
                        pairingController.softCancel()
                    } label: {
                        Label("Batalkan Pairing", systemImage: "xmark")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            } else if pairingController.pairingStatus != "idle" {
                Text(pairingController.pairingStatus)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardDecoration)
    }

    private var resolutionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                Task { await readCurrent() }
            } label: {
                HStack {
                    if isReading {
                        ProgressView()
                            .tint(.white)
                            .padding(.trailing, 4)
                    } else {
                        Image(systemName: "arrow.down.doc")
                            .foregroundStyle(Color(red: 0.58, green: 0.68, blue: 1.0))
                    }
                    Text(isReading ? "Membaca resolusi perangkat…" : "Baca Resolusi Perangkat")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    if hasReadDevice {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.cyan)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
            }
            .buttonStyle(.plain)
            .disabled(!canStartAirlift)

            if hasReadDevice {
                HStack {
                    Text("Resolusi Saat Ini")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Text(currentResolution)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                }

                HStack(spacing: 12) {
                    dimensionField(title: "Lebar", value: $widthText)
                    dimensionField(title: "Tinggi", value: $heightText)
                }

                Button {
                    showingPresets = true
                } label: {
                    Label("Pilih Preset Resolusi", systemImage: "rectangle.on.rectangle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .foregroundStyle(.white)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Color.purple.opacity(0.35), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)
                .disabled(isBusy)

                Button {
                    Task { await applyResolution() }
                } label: {
                    HStack(spacing: 8) {
                        if isApplying {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(isApplying ? "Menerapkan…" : "Terapkan Resolusi")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .foregroundStyle(.white)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                (!canStartAirlift || selectedResolution == nil)
                                    ? AnyShapeStyle(Color.gray.opacity(0.3))
                                    : AnyShapeStyle(accentGradient)
                            )
                    )
                }
                .buttonStyle(.plain)
                .disabled(!canStartAirlift || selectedResolution == nil)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardDecoration)
    }

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CADANGAN")
                .font(.caption.weight(.bold))
                .tracking(1.1)
                .foregroundStyle(Color.purple.opacity(0.9))

            Button {
                Task { await restoreBackup() }
            } label: {
                HStack(spacing: 8) {
                    if isRestoring {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    Text(isRestoring ? "Memulihkan…" : "Pulihkan Cadangan")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(.white)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.purple.opacity(0.35), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
            .disabled(!canStartAirlift)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardDecoration)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("STATUS")
                .font(.caption.weight(.bold))
                .tracking(1.1)
                .foregroundStyle(Color.purple.opacity(0.9))

            if hasError {
                DisclosureGroup("Detail koneksi") {
                    Text(statusMessage)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.white.opacity(0.75))
                        .textSelection(.enabled)
                        .padding(.top, 6)
                }
                .foregroundStyle(.white)
            } else {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardDecoration)
    }

    private var respringBar: some View {
        VStack(spacing: 0) {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                Button {
                    confirmingRespring = true
                } label: {
                    Label("Respring", systemImage: "arrow.triangle.2.circlepath")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .tint(.indigo)
                .disabled(isBusy)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            } else {
                fallbackRespringButton
            }
            #else
            fallbackRespringButton
            #endif
        }
    }

    private var fallbackRespringButton: some View {
        Button {
            confirmingRespring = true
        } label: {
            Label("Respring", systemImage: "arrow.triangle.2.circlepath")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(.white)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(isBusy ? AnyShapeStyle(Color.gray.opacity(0.3)) : AnyShapeStyle(accentGradient))
                )
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private func liquidToolbarButton(
        systemName: String,
        label: String,
        tintColor: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            Button(action: action) {
                Image(systemName: systemName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tintColor)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.glass)
            .accessibilityLabel(label)
        } else {
            fallbackToolbarButton(systemName: systemName, label: label, tintColor: tintColor, action: action)
        }
        #else
        fallbackToolbarButton(systemName: systemName, label: label, tintColor: tintColor, action: action)
        #endif
    }

    private func fallbackToolbarButton(
        systemName: String,
        label: String,
        tintColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .foregroundStyle(tintColor)
                .frame(width: 34, height: 34)
                .background(
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay(Circle().stroke(Color.purple.opacity(0.35), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var cardDecoration: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(cardSurface)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.purple.opacity(0.32), lineWidth: 1)
            )
    }

    private func dimensionField(title: String, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
            TextField(title, text: value)
                .font(.title3.monospacedDigit())
                .foregroundStyle(.white)
                .keyboardType(.numberPad)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.black.opacity(0.35))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.purple.opacity(0.28), lineWidth: 1)
                        )
                )
                .accessibilityLabel(title)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var firstLaunchNotice: some View {
        ZStack {
            Color.black.opacity(0.8).ignoresSafeArea()
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Langkah Mengubah Resolusi")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)

                    Text("Setelah berhasil menyimpan resolusi baru:")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))

                    instructionRow("Restart perangkatmu.", number: "1")
                    instructionRow("Buka iBaal Res.", number: "2")
                    instructionRow("Tekan Respring.", number: "3")
                }
                .padding(24)

                Button {
                    hasShownInstructions = true
                    withAnimation(.easeOut(duration: 0.2)) {
                        showingInstructions = false
                    }
                } label: {
                    Text("Mengerti")
                        .font(.system(size: 17, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .foregroundStyle(.white)
                        .background(accentGradient, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
            .frame(maxWidth: 360)
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.purple.opacity(0.35), lineWidth: 1)
            )
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func instructionRow(_ title: String, number: String) -> some View {
        HStack(spacing: 12) {
            Text(number)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(accentGradient, in: Circle())
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Pairing

    @MainActor
    private func importPairing(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let saved = try PairingStore.importFile(from: url)
            hasReadDevice = false
            widthText = ""
            heightText = ""
            currentResolution = "—"
            airliftStatus = "Belum diverifikasi"
            pairingName = saved.lastPathComponent
            statusMessage = "File pairing berhasil diimpor."
            hasError = false
        } catch {
            present(error)
        }
    }

    @MainActor
    private func pairTargetDevice() async {
        do {
            let path = try await pairingController.startAndWait()
            let saved = try PairingStore.importFile(from: URL(fileURLWithPath: path))
            hasReadDevice = false
            widthText = ""
            heightText = ""
            currentResolution = "—"
            airliftStatus = "Belum diverifikasi"
            pairingName = saved.lastPathComponent
            statusMessage = "Pairing berhasil. Baca perangkat untuk memverifikasi koneksi Airlift."
            hasError = false
        } catch {
            present(error)
        }
    }

    // MARK: - Baca / Terapkan Resolusi

    @MainActor
    private func readCurrent() async {
        guard PairingStore.currentURL != nil else {
            present(AirliftBridgeError.missingPairingFile)
            return
        }

        isReading = true
        hasReadDevice = false
        widthText = ""
        heightText = ""
        currentResolution = "—"
        airliftStatus = "Menghubungkan…"
        statusMessage = "Membuka sesi perangkat dan membaca konfigurasi layar."
        hasError = false
        defer { isReading = false }

        do {
            let data = try await AirliftBridge.readDisplayConfiguration(pairingURL: PairingStore.currentURL, targetHost: targetHost)
            guard let resolution = try ResolutionPlistEditor.values(from: data) else {
                throw ResolutionEditorError.invalidPropertyList
            }

            currentResolution = resolution.displayValue
            widthText = String(resolution.width)
            heightText = String(resolution.height)
            hasReadDevice = true
            airliftStatus = "Perangkat terverifikasi"
            statusMessage = "Konfigurasi layar berhasil dibaca melalui Airlift."
            hasError = false
        } catch {
            airliftStatus = "Koneksi gagal"
            hasReadDevice = false
            present(error)
        }
    }

    @MainActor
    private func applyResolution() async {
        guard hasReadDevice else {
            present(ResolutionEditorError.invalidPropertyList)
            return
        }
        guard let pairing = PairingStore.currentURL else {
            present(AirliftBridgeError.missingPairingFile)
            return
        }
        guard let width = Int(widthText), let height = Int(heightText) else {
            present(ResolutionEditorError.invalidNumber)
            return
        }
        isApplying = true
        defer { isApplying = false }

        do {
            try ResolutionPlistEditor.validate(width: width, height: height)
            let original = try await AirliftBridge.readDisplayConfiguration(pairingURL: pairing, targetHost: targetHost)
            try BackupStore.save(original)

            let modified = try ResolutionPlistEditor.applying(width: width, height: height, to: original)
            do {
                try await AirliftBridge.writeDisplayConfiguration(modified, pairingURL: pairing, targetHost: targetHost)
                let verified = try await AirliftBridge.readDisplayConfiguration(pairingURL: pairing, targetHost: targetHost)
                guard let actual = try ResolutionPlistEditor.values(from: verified),
                      actual == CanvasResolution(width: width, height: height) else {
                    throw ResolutionEditorError.verificationFailed
                }
            } catch {
                do {
                    try await AirliftBridge.writeDisplayConfiguration(original, pairingURL: pairing, targetHost: targetHost)
                } catch let rollbackError {
                    throw AirliftBridgeError.operationFailed(
                        "Gagal menerapkan: \(error.localizedDescription). Pemulihan otomatis juga gagal: \(rollbackError.localizedDescription). Tetap hubungkan perangkat dan pulihkan cadangan tersimpan."
                    )
                }
                throw error
            }

            currentResolution = "\(width) × \(height)"
            hasReadDevice = true
            restartRequired = true
            statusMessage = "Resolusi tersimpan dan terverifikasi. Restart perangkat, buka iBaal Res, lalu tekan Respring."
            hasError = false
        } catch {
            present(error)
        }
    }

    @MainActor
    private func restoreBackup() async {
        guard let pairing = PairingStore.currentURL else {
            present(AirliftBridgeError.missingPairingFile)
            return
        }
        isRestoring = true
        defer { isRestoring = false }

        do {
            let backup = try BackupStore.loadLatest()
            try await AirliftBridge.writeDisplayConfiguration(backup, pairingURL: pairing, targetHost: targetHost)
            let verified = try await AirliftBridge.readDisplayConfiguration(pairingURL: pairing, targetHost: targetHost)
            guard verified == backup else { throw ResolutionEditorError.verificationFailed }

            if let resolution = try ResolutionPlistEditor.values(from: verified) {
                currentResolution = resolution.displayValue
                widthText = String(resolution.width)
                heightText = String(resolution.height)
                hasReadDevice = true
            }
            restartRequired = true
            statusMessage = "Konfigurasi layar asli berhasil dipulihkan dan diverifikasi. Restart perangkat."
            hasError = false
        } catch {
            present(error)
        }
    }

    @MainActor
    private func runRespring() {
        guard NeoSpring.trigger() else {
            present(AirliftBridgeError.operationFailed("Aksi respring tidak dapat dijalankan. Restart perangkat secara manual."))
            return
        }
        restartRequired = false
        statusMessage = "Percobaan respring dimulai. Jika SpringBoard tidak memuat ulang, restart perangkat secara manual."
        hasError = false
    }

    @MainActor
    private func present(_ error: Error) {
        hasError = true
        statusMessage = error.localizedDescription

        if let bridgeError = error as? AirliftBridgeError {
            switch bridgeError {
            case .missingPairingFile:
                errorTitle = "File Pairing Diperlukan"
                errorMessage = "Impor atau buat file pairing terlebih dahulu sebelum menggunakan Airlift."
            case .operationFailed:
                errorTitle = "Airlift"
                errorMessage = "Operasi Airlift gagal.\n(File resolusi mungkin bermasalah. Buka Pengaturan → Layar & Kecerahan → Tampilan Zoom, pilih opsi kedua, lalu coba lagi.)"
            }
        } else {
            errorTitle = "Kesalahan"
            errorMessage = error.localizedDescription
        }

        showingError = true
    }
}
