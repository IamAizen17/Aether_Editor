import SwiftUI
import Photos
import UniformTypeIdentifiers

struct AudioLayerSettingsPanel: View {
    let settings: TimelineAudioSettings
    let frameRate: Int
    let currentFrame: Int
    let onChange: (TimelineAudioSettings) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var volume: Double
    @State private var volumeKeyframes: [TimelineKeyframe]
    @State private var effects: [AudioEffectPackage]
    @State private var showingGainGraph = false
    @State private var isMuted: Bool
    @State private var fadeInFrames: Double
    @State private var fadeOutFrames: Double

    init(settings: TimelineAudioSettings, frameRate: Int, currentFrame: Int = 0, onChange: @escaping (TimelineAudioSettings) -> Void) {
        self.settings = settings
        self.frameRate = TimelineTimebase.normalizedFrameRate(frameRate)
        self.currentFrame = max(currentFrame, 0)
        self.onChange = onChange
        _volume = State(initialValue: settings.volume)
        _volumeKeyframes = State(initialValue: settings.volumeKeyframes ?? [])
        _effects = State(initialValue: settings.effects ?? [])
        _isMuted = State(initialValue: settings.isMuted)
        _fadeInFrames = State(initialValue: Double(settings.fadeInFrames))
        _fadeOutFrames = State(initialValue: Double(settings.fadeOutFrames))
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: "waveform").font(.system(size: 18)).foregroundStyle(AetherTheme.accent)
                            .frame(width: 42, height: 42).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("AUDIO MIX").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(1.2).foregroundStyle(AetherTheme.accent)
                            Text("Layer gain and timing").font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                        }
                        Spacer()
                        Text(isMuted ? "MUTED" : "ACTIVE")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(isMuted ? .red : AetherTheme.accent)
                    }
                    .padding(14)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))

                    EffectParameterControl(
                        parameter: EffectParameterDefinition(key: "volume", title: "Volume", range: 0...4, step: 0.01, suffix: "×"),
                        value: volume
                    ) { value in
                        volume = value
                        commit()
                    }

                    HStack(spacing: 10) {
                        Button {
                            if volumeKeyframes.isEmpty, currentFrame > 0 {
                                volumeKeyframes = TimelineGraphEngine.addKeyframe(
                                    volumeKeyframes,
                                    property: "audioVolume",
                                    frame: 0,
                                    values: [volume]
                                )
                            }
                            volumeKeyframes = TimelineGraphEngine.addKeyframe(
                                volumeKeyframes,
                                property: "audioVolume",
                                frame: currentFrame,
                                values: [volume]
                            )
                            commit()
                            showingGainGraph = true
                        } label: {
                            Label("Add Gain Keyframe", systemImage: "plus.diamond")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AetherTheme.accent)

                        if !volumeKeyframes.isEmpty {
                            Button("Graph Editor") { showingGainGraph = true }
                                .buttonStyle(.bordered)
                        }
                        Spacer(minLength: 0)
                        Text("\(volumeKeyframes.count) keys")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(AetherTheme.secondaryText)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("AUDIO EFFECT CHAIN")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .tracking(1)
                                .foregroundStyle(AetherTheme.secondaryText)
                            Spacer()
                            Menu {
                                ForEach(AudioEffectPackageKind.allCases) { kind in
                                    Button {
                                        effects.append(AudioEffectPackage(kind: kind))
                                        commit()
                                    } label: {
                                        Label(kind.title, systemImage: "waveform")
                                    }
                                }
                            } label: {
                                Label("Add Effect", systemImage: "plus")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                        }
                        if effects.isEmpty {
                            Text("Add a parametric EQ, reverb or delay. Effects are ordered and processed per audio layer.")
                                .font(.system(size: 11))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                        ForEach(effects) { effect in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(effect.kind.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(AetherTheme.primaryText)
                                    Spacer()
                                    Toggle("Enabled", isOn: effectEnabledBinding(effect.id))
                                        .labelsHidden()
                                        .toggleStyle(AetherEffectToggleStyle())
                                    Button(role: .destructive) {
                                        effects.removeAll { $0.id == effect.id }
                                        commit()
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                }
                                if effect.isEnabled {
                                    switch effect.kind {
                                    case .parametricEQ:
                                        ForEach(1...3, id: \.self) { band in
                                            VStack(alignment: .leading, spacing: 7) {
                                                Toggle("Band \(band)", isOn: parameterBoolBinding(effect.id, key: "band\(band)Enabled"))
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .toggleStyle(AetherEffectToggleStyle())
                                                if effect.parameters["band\(band)Enabled", default: 1] >= 0.5 {
                                                    AetherRulerSlider(title: "Frequency", value: parameterBinding(effect.id, key: "band\(band)Frequency", fallback: [120, 1_000, 8_000][band - 1]), range: 20...24_000, step: 1, suffix: " Hz")
                                                    AetherRulerSlider(title: "Bandwidth", value: parameterBinding(effect.id, key: "band\(band)Bandwidth", fallback: 1), range: 0.05...5, step: 0.05, suffix: " oct")
                                                    AetherRulerSlider(title: "Boost / Cut", value: parameterBinding(effect.id, key: "band\(band)BoostCut", fallback: 0), range: -96...24, step: 0.5, suffix: " dB")
                                                }
                                            }
                                        }
                                    case .reverb:
                                        Picker("Room", selection: presetBinding(effect.id)) {
                                            Text("Small Room").tag(0.0)
                                            Text("Medium Room").tag(1.0)
                                            Text("Large Room").tag(2.0)
                                            Text("Medium Hall").tag(3.0)
                                            Text("Large Hall").tag(4.0)
                                            Text("Plate").tag(5.0)
                                            Text("Cathedral").tag(6.0)
                                        }
                                        .pickerStyle(.menu)
                                        AetherRulerSlider(title: "Wet / Dry", value: parameterBinding(effect.id, key: "wetDryMix", fallback: 25), range: 0...100, step: 1, suffix: "%")
                                    case .delay:
                                        AetherRulerSlider(title: "Delay Time", value: parameterBinding(effect.id, key: "delayTime", fallback: 0.35), range: 0...2, step: 0.01, suffix: " s")
                                        HStack {
                                            Text("Feedback")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(AetherTheme.secondaryText)
                                            Spacer()
                                            TextField("Feedback", value: parameterBinding(effect.id, key: "feedback", fallback: 20), format: .number)
                                                .keyboardType(.decimalPad)
                                                .multilineTextAlignment(.trailing)
                                                .textFieldStyle(.roundedBorder)
                                                .frame(width: 96)
                                        }
                                        AetherRulerSlider(title: "Low-pass Cutoff", value: parameterBinding(effect.id, key: "lowPassCutoff", fallback: 15_000), range: 10...24_000, step: 10, suffix: " Hz")
                                        AetherRulerSlider(title: "Wet / Dry", value: parameterBinding(effect.id, key: "wetDryMix", fallback: 25), range: 0...100, step: 1, suffix: "%")
                                    }
                                }
                            }
                            .padding(12)
                            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 11))
                        }
                    }
                    .padding(14)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))

                    Toggle(isOn: $isMuted) {
                        Label("Mute Layer", systemImage: "speaker.slash")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                    }
                    .tint(AetherTheme.accent)
                    .padding(14)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                    .onChange(of: isMuted) { _ in commit() }

                    EffectParameterControl(
                        parameter: EffectParameterDefinition(key: "fadeIn", title: "Fade In", range: 0...300, step: 1, suffix: " f"),
                        value: fadeInFrames
                    ) { value in
                        fadeInFrames = value
                        commit()
                    }
                    EffectParameterControl(
                        parameter: EffectParameterDefinition(key: "fadeOut", title: "Fade Out", range: 0...300, step: 1, suffix: " f"),
                        value: fadeOutFrames
                    ) { value in
                        fadeOutFrames = value
                        commit()
                    }
                    Text("Fade in: \(TimelineTimebase.seconds(for: Int(fadeInFrames), frameRate: frameRate), specifier: "%.2f") s  ·  Fade out: \(TimelineTimebase.seconds(for: Int(fadeOutFrames), frameRate: frameRate), specifier: "%.2f") s")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(AetherTheme.secondaryText)
                }
                .padding(16)
            }
            .background(AetherTheme.background)
            .navigationTitle("Audio Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(AetherTheme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingGainGraph) {
            TimelineGraphEditorPanel(keyframes: volumeKeyframes, currentFrame: currentFrame) { updated in
                volumeKeyframes = updated
                commit()
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func effectEnabledBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { effects.first(where: { $0.id == id })?.isEnabled ?? false },
            set: { value in
                guard let index = effects.firstIndex(where: { $0.id == id }) else { return }
                effects[index].isEnabled = value
                commit()
            }
        )
    }

    private func parameterBoolBinding(_ id: UUID, key: String) -> Binding<Bool> {
        Binding(
            get: { (effects.first(where: { $0.id == id })?.parameters[key] ?? 0) >= 0.5 },
            set: { value in setParameter(id, key: key, value: value ? 1 : 0) }
        )
    }

    private func parameterBinding(_ id: UUID, key: String, fallback: Double) -> Binding<Double> {
        Binding(
            get: { effects.first(where: { $0.id == id })?.parameters[key] ?? fallback },
            set: { value in setParameter(id, key: key, value: value) }
        )
    }

    private func presetBinding(_ id: UUID) -> Binding<Double> {
        parameterBinding(id, key: "preset", fallback: 1)
    }

    private func setParameter(_ id: UUID, key: String, value: Double) {
        guard let index = effects.firstIndex(where: { $0.id == id }), value.isFinite else { return }
        effects[index].parameters[key] = value
        commit()
    }

    private func commit() {
        onChange(TimelineAudioSettings(
            volume: volume,
            isMuted: isMuted,
            fadeInFrames: Int(fadeInFrames.rounded()),
            fadeOutFrames: Int(fadeOutFrames.rounded()),
            volumeKeyframes: volumeKeyframes,
            effects: effects
        ))
    }
}

@MainActor
struct CompositionExportPanel: View {
    let project: EditorProject
    let composition: TimelineComposition
    let repository: ProjectRepository
    @ObservedObject var service: CompositionExportService
    @ObservedObject var queueService: RenderQueueService
    @Environment(\.dismiss) private var dismiss
    @State private var selectedResolution = "Original"
    @State private var selectedFrameRate: Int
    @State private var selectedQuality = "High"
    @State private var exportedURL: URL?
    @State private var errorMessage: String?
    @State private var saveMessage: String?
    @State private var isSaving = false
    @State private var renderStartedAt: Date?
    @State private var lastProgressAt: Date?
    @State private var lastProgress = 0.0
    @State private var smoothedSecondsPerProgress: Double?
    @State private var renderClock = Date()
    @State private var availableStorageBytes: Int64?
    @State private var isCheckingStorage = true
    @State private var estimatedOutputBytes: Int64 = 0

    private let resolutions = ["Original", "480p", "720p", "1080p", "1440p", "2160p"]
    private let qualities = ["Low", "Medium", "High", "Ultra"]

    init(
        project: EditorProject,
        composition: TimelineComposition,
        repository: ProjectRepository,
        service: CompositionExportService,
        queueService: RenderQueueService
    ) {
        self.project = project
        self.composition = composition
        self.repository = repository
        self.service = service
        _queueService = ObservedObject(wrappedValue: queueService)
        _selectedFrameRate = State(initialValue: composition.frameRate)
    }

    private var frameRateOptions: [Int] {
        Array(Set([24, 30, 60, 120, composition.frameRate])).sorted()
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if service.isExporting {
                        exportingContent
                    } else if let exportedURL {
                        completedContent(url: exportedURL)
                    } else {
                        settingsContent
                    }
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(16)
            }
            .background(AetherTheme.background)
            .navigationTitle("Render Composition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(AetherTheme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(service.isExporting)
        .onChange(of: service.progress, perform: updateRenderEstimate)
        .onChange(of: selectedResolution) { _ in updateEstimatedOutputSize() }
        .onChange(of: selectedQuality) { _ in updateEstimatedOutputSize() }
        .onChange(of: selectedFrameRate) { _ in updateEstimatedOutputSize() }
        .task {
            await refreshAvailableStorage()
            updateEstimatedOutputSize()
        }
        .task(id: service.isExporting || queueService.isWorking) {
            while service.isExporting || queueService.isWorking {
                renderClock = Date()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .onDisappear { if service.isExporting { service.cancel() } }
    }

    private var settingsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel("RESOLUTION")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(resolutions, id: \.self) { resolution in
                        selectionButton(resolution, selected: selectedResolution == resolution) {
                            selectedResolution = resolution
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel("FRAME RATE")
                HStack(spacing: 7) {
                    ForEach(frameRateOptions, id: \.self) { rate in
                        selectionButton("\(rate)", selected: selectedFrameRate == rate) {
                            selectedFrameRate = rate
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel("ENCODING QUALITY")
                HStack(spacing: 7) {
                    ForEach(qualities, id: \.self) { quality in
                        selectionButton(quality, selected: selectedQuality == quality) {
                            selectedQuality = quality
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                Image(systemName: "info.circle")
                    .foregroundStyle(AetherTheme.accent)
                Text("H.264 MP4 · Timeline audio is mixed and included when present.")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(AetherTheme.secondaryText)
            }
            .padding(12)
            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            VStack(spacing: 8) {
                metricRow("AVAILABLE STORAGE", value: availableStorageLabel)
                metricRow("ESTIMATED OUTPUT", value: estimatedOutputBytes > 0 ? ByteCountFormatter.string(fromByteCount: estimatedOutputBytes, countStyle: .file) : "Calculating…")
                metricRow("RENDER TIME", value: "Live estimate during render")
            }
            .padding(12)
            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            Button(action: startExport) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.right.video")
                    Text("Start Render")
                    Spacer()
                    Text("\(dimensions.width) × \(dimensions.height)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .opacity(0.75)
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AetherTheme.background)
                .padding(15)
                .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            .disabled(queueService.isWorking || queueService.jobs.contains { $0.state == .queued || $0.state == .rendering })
            Button(action: queueRender) {
                Label("Add to Render Queue", systemImage: "text.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(13)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(AetherTheme.primaryText)
            }
            .buttonStyle(.plain)
            renderQueueContent
        }
    }

    private var renderQueueContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("RENDER QUEUE")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Button(queueService.isPaused ? "Resume" : "Pause after current") {
                    if queueService.isPaused { queueService.resume() }
                    else { queueService.pauseAfterCurrentRender() }
                }
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(AetherTheme.accent)
                .disabled(queueService.jobs.allSatisfy { $0.state != .queued && $0.state != .rendering })
            }
            if queueService.jobs.isEmpty {
                Text("No renders queued yet.")
                    .font(.system(size: 10))
                    .foregroundStyle(AetherTheme.subtleText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
                ForEach(queueService.jobs) { job in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(job.name)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                Text(job.state.title.uppercased())
                                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                                    .foregroundStyle(job.state == .failed ? Color.red : AetherTheme.secondaryText)
                                Text("\(job.settings.width) × \(job.settings.height) · \(job.settings.frameRate) FPS")
                                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                                    .foregroundStyle(AetherTheme.subtleText)
                            }
                            if job.state == .rendering {
                                ProgressView(value: job.progress)
                                    .tint(AetherTheme.accent)
                                HStack(spacing: 8) {
                                    Text("ELAPSED \(formatDuration(job.startedAt.map { renderClock.timeIntervalSince($0) } ?? 0))")
                                    Spacer(minLength: 2)
                                    Text("LEFT \(job.remainingSeconds.map { formatDuration(max($0 - renderClock.timeIntervalSince(job.progressUpdatedAt ?? renderClock), 0)) } ?? "Calculating…")")
                                }
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundStyle(AetherTheme.secondaryText)
                            }
                            if let error = job.errorMessage {
                                Text(error)
                                    .font(.system(size: 8))
                                    .foregroundStyle(Color.red)
                                    .lineLimit(2)
                            }
                        }
                        Spacer(minLength: 4)
                        if job.state == .queued {
                            Button {
                                let index = queueService.jobs.firstIndex(where: { $0.id == job.id }) ?? 0
                                queueService.move(job.id, to: max(index - 1, 0))
                            } label: { Image(systemName: "arrow.up").font(.system(size: 9, weight: .bold)) }
                                .accessibilityLabel("Move render up")
                            Button {
                                let index = queueService.jobs.firstIndex(where: { $0.id == job.id }) ?? 0
                                queueService.move(job.id, to: index + 1)
                            } label: { Image(systemName: "arrow.down").font(.system(size: 9, weight: .bold)) }
                                .accessibilityLabel("Move render down")
                            Button { queueService.cancel(job.id) } label: {
                                Image(systemName: "xmark.circle").font(.system(size: 12))
                            }
                            .accessibilityLabel("Cancel queued render")
                        } else if job.state == .rendering {
                            Button { queueService.cancel(job.id) } label: {
                                Image(systemName: "stop.circle").font(.system(size: 13))
                            }
                            .accessibilityLabel("Cancel render")
                        } else if job.state == .done {
                            ShareLink(item: job.outputURL) {
                                Image(systemName: "square.and.arrow.up").font(.system(size: 12))
                            }
                            .accessibilityLabel("Share rendered video")
                            Button { queueService.remove(job.id) } label: {
                                Image(systemName: "xmark").font(.system(size: 9))
                            }
                            .accessibilityLabel("Remove render from history")
                        } else {
                            Button { queueService.retry(job.id) } label: {
                                Image(systemName: "arrow.clockwise").font(.system(size: 12))
                            }
                            .accessibilityLabel("Retry render")
                            Button { queueService.remove(job.id) } label: {
                                Image(systemName: "xmark").font(.system(size: 9))
                            }
                            .accessibilityLabel("Remove render")
                        }
                    }
                    .foregroundStyle(AetherTheme.secondaryText)
                    .padding(10)
                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            if let error = queueService.persistenceError {
                Text("Queue persistence: \(error)")
                    .font(.system(size: 8))
                    .foregroundStyle(Color.red)
            }
        }
        .padding(12)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
    }

    private var exportingContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("RENDERING VIDEO")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Text("\(Int(service.progress * 100))%")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.primaryText)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(AetherTheme.elevated)
                    Capsule().fill(AetherTheme.accent)
                        .frame(width: geometry.size.width * service.progress)
                }
            }
            .frame(height: 7)
            HStack {
                metricRow("ELAPSED", value: renderStartedAt.map { formatDuration(renderClock.timeIntervalSince($0)) } ?? "—")
                Spacer()
                metricRow("REMAINING", value: remainingRenderLabel)
            }
            Text("Rendering composition frames, encoding H.264 and muxing timeline audio when present.")
                .font(.system(size: 11))
                .foregroundStyle(AetherTheme.secondaryText)
            Button(role: .destructive) {
                service.cancel()
            } label: {
                Label("Cancel Render", systemImage: "xmark.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(13)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(14)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 15))
    }

    private func completedContent(url: URL) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(AetherTheme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Render complete")
                        .font(.system(size: 14, weight: .bold))
                    Text(url.lastPathComponent)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .lineLimit(1)
                }
            }
            ShareLink(item: url) {
                Label("Share MP4", systemImage: "square.and.arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(13)
                    .background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(AetherTheme.background)
            }
            Button {
                saveToPhotos(url)
            } label: {
                Label(isSaving ? "Saving…" : "Save to Photos", systemImage: "photo.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(13)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(AetherTheme.primaryText)
            }
            .disabled(isSaving)
            if let saveMessage {
                Text(saveMessage)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(AetherTheme.secondaryText)
            }
            Button("Render Another") {
                exportedURL = nil
                errorMessage = nil
                saveMessage = nil
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(AetherTheme.accent)
        }
        .padding(14)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 15))
    }

    private var availableStorageLabel: String {
        if isCheckingStorage { return "Checking…" }
        guard let availableStorageBytes else { return "Unavailable" }
        return ByteCountFormatter.string(fromByteCount: availableStorageBytes, countStyle: .file)
    }

    private func refreshAvailableStorage() async {
        let capacity = await Task.detached(priority: .utility) { () -> Int64? in
            do {
                return try URL(fileURLWithPath: NSHomeDirectory())
                    .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
                    .volumeAvailableCapacityForImportantUsage
            } catch {
                return nil
            }
        }.value
        availableStorageBytes = capacity
        isCheckingStorage = false
    }

    private func calculateEstimatedOutputBytes() -> Int64 {
        let outputComposition = TimelineComposition(
            id: composition.id,
            name: composition.name,
            width: dimensions.width,
            height: dimensions.height,
            frameRate: composition.frameRate,
            durationFrames: composition.durationFrames,
            revision: composition.revision,
            layers: composition.layers
        )
        let baseBitrate = Double(CompositionExportSettings.recommended(for: outputComposition).averageBitRate)
        let multiplier: Double
        switch selectedQuality {
        case "Low": multiplier = 0.5
        case "Medium": multiplier = 0.75
        case "Ultra": multiplier = 1.5
        default: multiplier = 1
        }
        let audioBitrate = TimelineAudioScheduler.segments(in: composition, project: project).isEmpty ? 0.0 : 256_000.0
        let frames = TimelineEngine.timelineDurationFrames(for: composition)
        let seconds = Double(frames) / Double(max(composition.frameRate, 1))
        return Int64((((baseBitrate * multiplier + audioBitrate) * seconds / 8) * 1.08).rounded(.up))
    }

    private func updateEstimatedOutputSize() {
        estimatedOutputBytes = calculateEstimatedOutputBytes()
    }

    private var remainingRenderLabel: String {
        guard let secondsPerProgress = smoothedSecondsPerProgress,
              service.progress < 1 else { return service.progress >= 1 ? "00:00" : "Calculating…" }
        let estimatedRemaining = secondsPerProgress * (1 - service.progress)
        let elapsedSinceUpdate = lastProgressAt.map { max(renderClock.timeIntervalSince($0), 0) } ?? 0
        return formatDuration(max(estimatedRemaining - elapsedSinceUpdate, 0))
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "—" }
        let total = Int(seconds.rounded(.up))
        return String(format: "%02d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
    }

    private func metricRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .tracking(0.6)
                .foregroundStyle(AetherTheme.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(AetherTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private func updateRenderEstimate(_ progress: Double) {
        let now = Date()
        guard let previousDate = lastProgressAt, progress > lastProgress, progress < 1 else {
            lastProgress = progress
            lastProgressAt = now
            renderClock = now
            return
        }
        let delta = progress - lastProgress
        let sample = now.timeIntervalSince(previousDate) / delta
        if sample.isFinite, sample > 0 {
            smoothedSecondsPerProgress = smoothedSecondsPerProgress.map { $0 * 0.75 + sample * 0.25 } ?? sample
        }
        lastProgress = progress
        lastProgressAt = now
        renderClock = now
    }

    private var dimensions: (width: Int, height: Int) {
        let targetLongEdge: CGFloat
        switch selectedResolution {
        case "480p": targetLongEdge = 854
        case "720p": targetLongEdge = 1280
        case "1080p": targetLongEdge = 1920
        case "1440p": targetLongEdge = 2560
        case "2160p": targetLongEdge = 3840
        default: targetLongEdge = CGFloat(max(composition.width, composition.height))
        }
        let scale = targetLongEdge / CGFloat(max(composition.width, composition.height))
        let width = max(Int((CGFloat(composition.width) * scale).rounded()) & ~1, 2)
        let height = max(Int((CGFloat(composition.height) * scale).rounded()) & ~1, 2)
        return (width, height)
    }

    private func makeSettings() -> CompositionExportSettings {
        let outputComposition = TimelineComposition(
            id: composition.id,
            name: composition.name,
            width: dimensions.width,
            height: dimensions.height,
            frameRate: composition.frameRate,
            durationFrames: composition.durationFrames,
            revision: composition.revision,
            layers: composition.layers
        )
        let recommended = CompositionExportSettings.recommended(for: outputComposition)
        let multiplier: Double
        switch selectedQuality {
        case "Low": multiplier = 0.5
        case "Medium": multiplier = 0.75
        case "Ultra": multiplier = 1.5
        default: multiplier = 1
        }
        return CompositionExportSettings(
            width: dimensions.width,
            height: dimensions.height,
            frameRate: selectedFrameRate,
            averageBitRate: Int(Double(recommended.averageBitRate) * multiplier)
        )
    }

    private func queueRender() {
        errorMessage = nil
        guard !isCheckingStorage else {
            errorMessage = "Checking available storage. Try again in a moment."
            return
        }
        let requiredStorage = calculateEstimatedOutputBytes() * 2
        if let availableStorageBytes, availableStorageBytes < requiredStorage {
            errorMessage = "Not enough free storage for the estimated render and temporary audio files."
            return
        }
        do {
            try queueService.enqueue(
                project: project,
                compositionID: composition.id,
                settings: makeSettings()
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startExport() {
        errorMessage = nil
        guard !isCheckingStorage else {
            errorMessage = "Checking available storage. Try again in a moment."
            return
        }
        let requiredStorage = calculateEstimatedOutputBytes() * 2
        if let availableStorageBytes, availableStorageBytes < requiredStorage {
            errorMessage = "Not enough free storage for the estimated render and temporary audio files."
            return
        }
        renderStartedAt = Date()
        lastProgressAt = renderStartedAt
        lastProgress = 0
        smoothedSecondsPerProgress = nil
        let settings = makeSettings()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Aether-\(UUID().uuidString).mp4")
        Task {
            do {
                exportedURL = try await service.export(
                    project: project,
                    compositionID: composition.id,
                    repository: repository,
                    outputURL: url,
                    settings: settings
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func saveToPhotos(_ url: URL) {
        isSaving = true
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized else {
                DispatchQueue.main.async {
                    isSaving = false
                    saveMessage = "Photo library access was not granted."
                }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            } completionHandler: { success, error in
                DispatchQueue.main.async {
                    isSaving = false
                    saveMessage = success ? "Saved to Photos." : (error?.localizedDescription ?? "Could not save the video.")
                }
            }
        }
    }

    private func sectionLabel(_ value: String) -> some View {
        Text(value)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(AetherTheme.secondaryText)
    }

    private func selectionButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(selected ? AetherTheme.accent : AetherTheme.surface,
                            in: RoundedRectangle(cornerRadius: 9))
                .foregroundStyle(selected ? AetherTheme.background : AetherTheme.primaryText)
                .overlay(RoundedRectangle(cornerRadius: 9)
                    .stroke(selected ? AetherTheme.accent : AetherTheme.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct LayerBlendSettingsPanel: View {
    let blendMode: TimelineBlendMode
    let opacity: Double
    let onChange: (TimelineBlendMode, Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedMode: TimelineBlendMode
    @State private var opacityValue: Double

    init(
        blendMode: TimelineBlendMode,
        opacity: Double,
        onChange: @escaping (TimelineBlendMode, Double) -> Void
    ) {
        self.blendMode = blendMode
        self.opacity = min(max(opacity.isFinite ? opacity : 100, 0), 100)
        self.onChange = onChange
        _selectedMode = State(initialValue: blendMode)
        _opacityValue = State(initialValue: min(max(opacity.isFinite ? opacity : 100, 0), 100))
    }

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("BLEND MODE")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(0.9)
                            .foregroundStyle(AetherTheme.secondaryText)
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(TimelineBlendMode.allCases) { mode in
                                Button {
                                    selectedMode = mode
                                    commit()
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(mode.title)
                                            .font(.system(size: 11, weight: .semibold))
                                        Spacer(minLength: 0)
                                        if selectedMode == mode {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 12, weight: .semibold))
                                        }
                                    }
                                    .foregroundStyle(selectedMode == mode ? AetherTheme.background : AetherTheme.primaryText)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 12)
                                    .background(selectedMode == mode ? AetherTheme.accent : AetherTheme.surface,
                                                in: RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10)
                                        .stroke(selectedMode == mode ? AetherTheme.accent : AetherTheme.separator, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    EffectParameterControl(
                        parameter: EffectParameterDefinition(key: "opacity", title: "Opacity", range: 0...100, step: 1, suffix: "%"),
                        value: opacityValue
                    ) { value in
                        opacityValue = value
                        commit()
                    }
                }
                .padding(16)
            }
            .background(AetherTheme.background)
            .navigationTitle("Blending & Opacity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(AetherTheme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func commit() {
        onChange(selectedMode, opacityValue)
    }
}

struct ElementsPanel: View {
    let currentProjectID: UUID
    let onAdd: (TimelineLayerSource, String) -> Void
    let onImportProject: (EditorProject, Bool) -> Void
    @EnvironmentObject private var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var showingProjects = false
    @State private var includeMedia = true
    private let items: [(String, String, TimelineLayerSource?)] = [
        ("Null", "point.3.connected.trianglepath.dotted", .null),
        ("Empty Group", "folder.badge.plus", .group),
        ("Project", "square.stack.3d.up", nil),
    ]
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 15) {
                Text("ELEMENTS").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(1.5).foregroundStyle(AetherTheme.accent)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(items, id: \.0) { item in
                        Button {
                            if item.0 == "Project" { showingProjects = true }
                            else if let source = item.2 { onAdd(source, item.0); dismiss() }
                        } label: {
                            VStack(spacing: 9) {
                                Image(systemName: item.1).font(.system(size: 21, weight: .medium))
                                    .foregroundStyle(AetherTheme.accent)
                                Text(item.0).font(.system(size: 10, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                    .multilineTextAlignment(.center).lineLimit(2).frame(height: 28)
                            }
                            .frame(maxWidth: .infinity).frame(height: 106)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AetherTheme.separator, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Nulls are non-rendering control layers. Empty groups organize related layers.")
                    .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                Spacer()
            }
            .padding(18).background(AetherTheme.background)
            .navigationTitle("Elements").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(isPresented: $showingProjects) {
                NavigationView {
                    VStack(spacing: 0) {
                        Toggle("Include imported media", isOn: $includeMedia).font(.system(size: 12, weight: .medium))
                            .tint(AetherTheme.accent).padding(16)
                        Text(includeMedia ? "Media files are copied into this project." : "Only layers and nested compositions are imported.")
                            .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 8)
                        List(store.projects.filter { $0.id != currentProjectID }) { project in
                            Button {
                                onImportProject(project, includeMedia)
                                showingProjects = false
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(project.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                    Text("\(project.width) × \(project.height) · \(project.frameRate) FPS")
                                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                                }
                            }
                        }
                    }
                    .background(AetherTheme.background).navigationTitle("Import Project").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showingProjects = false } } }
                }
            }
        }
    }
}

struct EffectsPanel: View {
    let effects: [TimelineEffect]
    let packageEffects: [TimelinePackageEffect]
    let currentFrame: Int
    let availableLayers: [TimelineLayer]
    let project: EditorProject
    @ObservedObject var previewFrameStore: CompositionPreviewFrameStore
    let onChange: ([TimelineEffect]) -> Void
    let onPackageChange: ([TimelinePackageEffect]) -> Void
    let onPackageLibraryChanged: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var stack: [TimelineEffect] = []
    @State private var packageStack: [TimelinePackageEffect] = []
    @State private var installedPackages: [CompiledEffectPackage] = []
    @State private var packageRevision = 0
    @State private var selectedPackageEffectID: UUID?
    @State private var collapsedTypedGroups: Set<String> = []
    @State private var showingPackageLibrary = false
    @State private var showingPackageImporter = false
    @State private var shouldPresentPackageImporter = false
    @State private var packageLoadError: String?
    @State private var packageLoadDiagnostics: [String] = []
    @State private var isReorderingEffects = false
    @State private var selectedEffectID: UUID?
    @State private var showingLibrary = false
    @State private var showingSavedEffects = false
    @State private var showingSavePrompt = false
    @State private var presetName = ""
    @State private var savedPresets: [SavedEffectStack] = []
    @State private var copiedEffects: [TimelineEffect]?
    @State private var copiedPackageEffects: [TimelinePackageEffect]?
    @State private var presetEffectsToSave: [TimelineEffect]?
    @State private var showingEffectDetails = false
    @State private var projectThumbnail: UIImage?

    private var effectPreviewImage: UIImage? {
        switch project.previewSettings.effectPreviewSource {
        case "Current Frame":
            return previewFrameStore.frame?.image ?? projectThumbnail
        case "Project Thumbnail":
            return projectThumbnail
        default:
            return nil
        }
    }

    private var effectPreviewIdentity: String {
        switch project.previewSettings.effectPreviewSource {
        case "Current Frame":
            return "frame-\(previewFrameStore.frame?.sequence ?? 0)-thumbnail-\(projectThumbnail == nil ? 0 : 1)"
        case "Project Thumbnail":
            return "thumbnail-\(project.id.uuidString)-\(project.modifiedAt.timeIntervalSince1970)-\(projectThumbnail == nil ? 0 : 1)"
        default:
            return "aether-default"
        }
    }

    private var packageDiagnosticsBanner: some View {
            if !packageLoadDiagnostics.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Some effect packages were skipped")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                        Spacer()
                        Text("\(packageLoadDiagnostics.count)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.orange)
                    }
                    Text("Other effects remain available. These packages failed validation or compilation:")
                        .font(.system(size: 9))
                        .foregroundStyle(AetherTheme.secondaryText)
                    ForEach(0..<min(packageLoadDiagnostics.count, 3), id: \.self) { index in
                        Text(packageLoadDiagnostics[index])
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(AetherTheme.subtleText)
                            .lineLimit(2)
                    }
                    if packageLoadDiagnostics.count > 3 {
                        Text("+\(packageLoadDiagnostics.count - 3) more diagnostics")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.orange)
                    }
                }
                .padding(11)
                .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AetherTheme.separator, lineWidth: 0.7))
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
    }

    private var effectComparisonPreview: some View {
        EffectComparisonPreview(
            effects: stack.filter(\.isEnabled),
            packageEffects: packageStack.filter(\.isEnabled),
            installedPackages: installedPackages,
            packageRevision: packageRevision,
            currentFrame: currentFrame,
            sourceImage: effectPreviewImage,
            sourceIdentity: effectPreviewIdentity
        )
        .frame(height: 156)
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    private var selectedEffect: TimelineEffect? {
        stack.first { $0.id == selectedEffectID }
    }

    private var selectedPackageEffect: TimelinePackageEffect? {
        packageStack.first { $0.id == selectedPackageEffectID }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 12) {
                Button {
                    if selectedEffectID != nil || selectedPackageEffectID != nil {
                        selectedEffectID = nil
                        selectedPackageEffectID = nil
                    } else {
                        dismiss()
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AetherTheme.primaryText)
                        .frame(width: 40, height: 42)
                }
                Spacer()
                Menu {
                    Button { copiedEffects = stack } label: { Label("Copy Effects", systemImage: "doc.on.doc") }
                    Button { copiedPackageEffects = packageStack } label: { Label("Copy Package Stack", systemImage: "square.on.square") }
                    Button {
                        guard let copiedPackageEffects else { return }
                        packageStack = copiedPackageEffects.map { var item = $0; item.id = UUID(); return item }
                        commitPackages()
                    } label: { Label("Paste Package Stack", systemImage: "doc.on.clipboard") }
                    .disabled(copiedPackageEffects == nil)
                    Button {
                        guard let copiedEffects else { return }
                        stack = copiedEffects.map { var item = $0; item.id = UUID(); return item }
                        commit()
                    } label: { Label("Paste Effects", systemImage: "doc.on.clipboard") }
                    .disabled(copiedEffects == nil)
                    Button {
                        presetName = "My Effect Stack"
                        presetEffectsToSave = stack
                        showingSavePrompt = true
                    } label: { Label("Save Effects", systemImage: "square.and.arrow.down") }
                    Button { showingSavedEffects = true } label: { Label("My Effects", systemImage: "square.grid.2x2") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .frame(width: 40, height: 42)
                }
            }
            .frame(width: 52)
            .padding(.vertical, 12)
            .background(AetherTheme.surface.opacity(0.72))

            Rectangle().fill(AetherTheme.separator).frame(width: 1)

            VStack(spacing: 0) {
                effectComparisonPreview
                packageDiagnosticsBanner
                if let effect = selectedEffect {
                    effectDetails(effect)
                } else if let packageEffect = selectedPackageEffect {
                    packageEffectDetails(packageEffect)
                } else {
                    effectStack
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(AetherTheme.background)
        .onAppear {
            stack = effects
            packageStack = packageEffects
            savedPresets = loadPresets()
            loadInstalledPackages()
        }
        .task(id: project.modifiedAt) {
            let data = await ProjectThumbnailService().thumbnailData(for: project)
            projectThumbnail = data.flatMap(UIImage.init(data:))
        }
        .sheet(isPresented: $showingLibrary) {
            EffectLibraryPanel(packages: installedPackages) { package in
                let reference = TimelinePackageEffect(
                    packageID: package.manifest.id,
                    packageVersion: package.manifest.version
                )
                packageStack.append(reference)
                selectedEffectID = nil
                selectedPackageEffectID = reference.id
                commitPackages()
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingPackageLibrary, onDismiss: {
            if shouldPresentPackageImporter {
                showingPackageImporter = true
                shouldPresentPackageImporter = false
            }
        }) {
            InstalledEffectPackageLibraryPanel(packages: installedPackages, errorMessage: packageLoadError, onImport: {
                showingPackageLibrary = false
                shouldPresentPackageImporter = true
            }) { package in
                let reference = TimelinePackageEffect(packageID: package.manifest.id, packageVersion: package.manifest.version)
                packageStack.append(reference)
                selectedEffectID = nil
                selectedPackageEffectID = reference.id
                commitPackages()
                showingPackageLibrary = false
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .fileImporter(isPresented: $showingPackageImporter, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let hasSecurityScope = url.startAccessingSecurityScopedResource()
                DispatchQueue.global(qos: .userInitiated).async {
                    defer { if hasSecurityScope { url.stopAccessingSecurityScopedResource() } }
                    let installation = Result { try EffectPackageService().install(at: url) }
                    DispatchQueue.main.async {
                        switch installation {
                        case .success(let package):
                            installedPackages.removeAll { $0.manifest.id == package.manifest.id }
                            installedPackages.append(package)
                            onPackageLibraryChanged()
                            let reference = TimelinePackageEffect(packageID: package.manifest.id, packageVersion: package.manifest.version)
                            packageStack.append(reference)
                            selectedPackageEffectID = reference.id
                            commitPackages()
                            packageRevision += 1
                            packageLoadError = nil
                        case .failure(let error):
                            packageLoadError = error.localizedDescription
                            showingPackageLibrary = true
                        }
                    }
                }
            case .failure(let error):
                packageLoadError = error.localizedDescription
                showingPackageLibrary = true
            }
        }
        .sheet(isPresented: $showingSavedEffects) {
            SavedEffectStacksPanel(presets: savedPresets) { preset in
                stack = preset.effects.map { var effect = $0; effect.id = UUID(); return effect }
                selectedEffectID = nil
                commit()
                showingSavedEffects = false
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .alert("Save Effect Stack", isPresented: $showingSavePrompt) {
            TextField("Preset name", text: $presetName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { savePreset() }
        } message: {
            Text("Save the current effects and their parameter values to My Effects.")
        }
        .alert("Effect Details", isPresented: $showingEffectDetails) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(selectedEffect?.kind.category ?? "Effect")
        }
    }

    private var effectStack: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("EFFECTS").font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(1.4).foregroundStyle(AetherTheme.accent)
                    Text("Effect stack").font(.system(size: 20, weight: .bold)).foregroundStyle(AetherTheme.primaryText)
                }
                Spacer()
                HStack(spacing: 7) {
                    if !stack.isEmpty || !packageStack.isEmpty {
                        Button {
                            isReorderingEffects.toggle()
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            Text(isReorderingEffects ? "Done" : "Reorder")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(isReorderingEffects ? AetherTheme.accent : AetherTheme.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                    Button { showingPackageLibrary = true } label: {
                        Image(systemName: "shippingbox")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .frame(width: 36, height: 36)
                            .background(AetherTheme.elevated, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add installed effect package")
                    Button { showingLibrary = true } label: {
                        Label("Add Effect", systemImage: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AetherTheme.background)
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .background(AetherTheme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 12)

            HStack {
                Text("APPLIED EFFECTS").font(.system(size: 8, weight: .bold, design: .monospaced)).tracking(1).foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Text("\(stack.filter(\.isEnabled).count + packageStack.filter(\.isEnabled).count) ACTIVE · \(stack.count + packageStack.count) TOTAL")
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(AetherTheme.subtleText)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            if stack.isEmpty && packageStack.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "camera.filters").font(.system(size: 25, weight: .light)).foregroundStyle(AetherTheme.secondaryText)
                    Text("No effects applied").font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                    Text("Add an effect to build this layer's processing stack.")
                        .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(stack) { effect in
                        HStack(spacing: 10) {
                            Button {
                                update(effect.id) { $0.isEnabled.toggle() }
                            } label: {
                                Image(systemName: effect.isEnabled ? "eye" : "eye.slash")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(effect.isEnabled ? AetherTheme.accent : AetherTheme.subtleText)
                                    .frame(width: 28, height: 34)
                            }
                            .buttonStyle(.plain)
                            Button { selectedEffectID = effect.id } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: effect.kind.symbol).font(.system(size: 14)).foregroundStyle(AetherTheme.accent)
                                        .frame(width: 30, height: 30).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 8))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(effect.kind.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                        Text(effect.kind.category.uppercased()).font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                                    }
                                    Spacer()
                                    Text(effect.isEnabled ? "ON" : "OFF")
                                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                                        .foregroundStyle(effect.isEnabled ? AetherTheme.accent : AetherTheme.subtleText)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 4)
                                        .background(effect.isEnabled ? AetherTheme.accent.opacity(0.10) : AetherTheme.elevated, in: Capsule())
                                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(AetherTheme.subtleText)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .listRowBackground(AetherTheme.surface)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 12))
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(AetherTheme.separator).frame(height: 0.5).padding(.leading, 48)
                        }
                    }
                    .onMove { source, destination in stack.move(fromOffsets: source, toOffset: destination); commit() }
                    .onDelete { offsets in
                        let removed = offsets.map { stack[$0].id }
                        stack.remove(atOffsets: offsets)
                        if let selectedEffectID, removed.contains(selectedEffectID) { self.selectedEffectID = nil }
                        commit()
                    }
                    Section {
                        ForEach(packageStack) { effect in
                            HStack(spacing: 10) {
                                Button { updatePackage(effect.id) { $0.isEnabled.toggle() } } label: {
                                    Image(systemName: effect.isEnabled ? "eye" : "eye.slash")
                                        .foregroundStyle(effect.isEnabled ? AetherTheme.accent : AetherTheme.subtleText)
                                        .frame(width: 28, height: 34)
                                }
                                .buttonStyle(.plain)
                                Button {
                                    selectedEffectID = nil
                                    selectedPackageEffectID = effect.id
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "shippingbox.fill").font(.system(size: 14)).foregroundStyle(AetherTheme.accent)
                                            .frame(width: 30, height: 30).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 8))
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(installedPackages.first(where: { $0.manifest.id == effect.packageID })?.manifest.name ?? effect.packageID)
                                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                            Text("PACKAGE · \(effect.packageVersion)").font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                                        }
                                        Spacer()
                                        Text(effect.isEnabled ? "ON" : "OFF")
                                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                                            .foregroundStyle(effect.isEnabled ? AetherTheme.accent : AetherTheme.subtleText)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 4)
                                            .background(effect.isEnabled ? AetherTheme.accent.opacity(0.10) : AetherTheme.elevated, in: Capsule())
                                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(AetherTheme.subtleText)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .listRowBackground(AetherTheme.surface)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 12))
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(AetherTheme.separator).frame(height: 0.5).padding(.leading, 48)
                            }
                        }
                        .onMove { source, destination in packageStack.move(fromOffsets: source, toOffset: destination); commitPackages() }
                        .onDelete { offsets in
                            let removed = offsets.map { packageStack[$0].id }
                            packageStack.remove(atOffsets: offsets)
                            if let selectedPackageEffectID, removed.contains(selectedPackageEffectID) { self.selectedPackageEffectID = nil }
                            commitPackages()
                        }
                    } header: {
                        Text("INSTALLED PACKAGES").font(.system(size: 8, weight: .bold, design: .monospaced)).tracking(1).foregroundStyle(AetherTheme.secondaryText)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.editMode, .constant(isReorderingEffects ? .active : .inactive))
            }
        }
    }

    private func effectDetails(_ effect: TimelineEffect) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: effect.kind.symbol).font(.system(size: 15)).foregroundStyle(AetherTheme.accent)
                Text(effect.kind.title).font(.system(size: 15, weight: .bold)).foregroundStyle(AetherTheme.primaryText).lineLimit(1)
                Spacer()
                Menu {
                    Button { showingEffectDetails = true } label: { Label("Effect Details", systemImage: "info.circle") }
                    Button {
                        update(effect.id) { $0.parameters = $0.kind.defaultParameters }
                    } label: { Label("Reset to Defaults", systemImage: "arrow.counterclockwise") }
                    Button {
                        var duplicate = effect
                        duplicate.id = UUID()
                        stack.append(duplicate)
                        selectedEffectID = duplicate.id
                        commit()
                    } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                    Button { copiedEffects = [effect] } label: { Label("Copy Effect", systemImage: "doc.on.doc") }
                    Button {
                        presetName = effect.kind.title
                        presetEffectsToSave = [effect]
                        showingSavePrompt = true
                    } label: { Label("Save as Effect Preset", systemImage: "square.and.arrow.down") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 18)).foregroundStyle(AetherTheme.secondaryText).frame(width: 34, height: 34)
                }
            }
            .padding(.horizontal, 15).padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }

            EffectComparisonPreview(effects: [effect].filter(\.isEnabled), currentFrame: currentFrame, sourceImage: effectPreviewImage, sourceIdentity: effectPreviewIdentity)
                .frame(height: 156)
                .padding(14)

            ScrollView {
                VStack(spacing: 16) {
                    ForEach(effect.kind.parameterDefinitions) { parameter in
                        let value = effect.parameters[parameter.key] ?? effect.kind.defaultParameters[parameter.key] ?? 0
                        EffectParameterControl(parameter: parameter, value: value) { newValue in
                            update(effect.id) { $0.parameters[parameter.key] = newValue }
                        }
                    }
                    if effect.kind.parameterDefinitions.isEmpty {
                        Text("This effect has no adjustable parameters.")
                            .font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(16)
            }
        }
    }

    private func packageEffectDetails(_ effect: TimelinePackageEffect) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "shippingbox.fill").font(.system(size: 15)).foregroundStyle(AetherTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(installedPackages.first(where: { $0.manifest.id == effect.packageID })?.manifest.name ?? effect.packageID)
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(AetherTheme.primaryText).lineLimit(1)
                    Text("PACKAGE · \(effect.packageVersion)").font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                }
                Spacer()
                Toggle("Enable Effect", isOn: Binding(
                    get: { effect.isEnabled },
                    set: { enabled in updatePackage(effect.id) { $0.isEnabled = enabled } }
                ))
                .labelsHidden()
                .toggleStyle(AetherEffectToggleStyle())
                .accessibilityLabel("Enable effect")
                Menu {
                    Button {
                        updatePackage(effect.id) {
                            $0.parameters = [:]
                            $0.typedParameters = nil
                            $0.keyframes = nil
                        }
                    } label: { Label("Reset Parameters", systemImage: "arrow.counterclockwise") }
                    Button {
                        var duplicate = effect
                        duplicate.id = UUID()
                        packageStack.append(duplicate)
                        selectedPackageEffectID = duplicate.id
                        commitPackages()
                    } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                    Button(role: .destructive) {
                        packageStack.removeAll { $0.id == effect.id }
                        selectedPackageEffectID = nil
                        commitPackages()
                    } label: { Label("Remove Package Effect", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 18)).foregroundStyle(AetherTheme.secondaryText).frame(width: 34, height: 34)
                }
            }
            .padding(.horizontal, 15).padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rectangle().fill(AetherTheme.separator).frame(height: 1) }

            EffectComparisonPreview(effects: [], packageEffects: [effect].filter(\.isEnabled),
                installedPackages: installedPackages, packageRevision: packageRevision, currentFrame: currentFrame, sourceImage: effectPreviewImage, sourceIdentity: effectPreviewIdentity)
                .frame(height: 156)
                .padding(14)

            ScrollView {
                VStack(spacing: 16) {
                    if let package = installedPackages.first(where: {
                        $0.manifest.id == effect.packageID && $0.manifest.supportsVersion(effect.packageVersion)
                    }) {
                        if package.manifest.shaderContractVersion == 2 {
                            typedPackageParameterSections(package.manifest.typedParameters ?? [], effect: effect, package: package)
                            if package.manifest.id == "com.aether.builtin.tint" {
                                Button {
                                    swapTintColors(effect.id)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "arrow.up.arrow.down")
                                        Text("Swap Colors")
                                        Spacer()
                                        Text("BLACK ↔ WHITE")
                                            .font(.system(size: 8, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(AetherTheme.secondaryText)
                                    }
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(AetherTheme.primaryText)
                                    .padding(12)
                                    .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Swap Tint black and white colors")
                            }
                            if (package.manifest.typedParameters ?? []).isEmpty {
                                Text("This package has no adjustable parameters.")
                                    .font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        } else {
                            ForEach(package.manifest.parameters, id: \.key) { parameter in
                                let definition = EffectParameterDefinition(
                                    key: parameter.key,
                                    title: parameter.title,
                                    range: parameter.minimum...parameter.maximum,
                                    step: parameter.step,
                                    suffix: parameter.unit ?? ""
                                )
                                let evaluated = EffectParameterEvaluator.evaluate(
                                    definitions: package.manifest.parameters,
                                    baseValues: effect.parameters,
                                    keyframes: effect.keyframes ?? [],
                                    atFrame: currentFrame
                                )
                                HStack(alignment: .center, spacing: 8) {
                                    EffectParameterControl(parameter: definition, value: evaluated[parameter.key] ?? parameter.defaultValue) { value in
                                        setPackageParameter(effect.id, parameter: parameter, value: value, atFrame: currentFrame)
                                    }
                                    if parameter.supportsAnimation {
                                        let isKeyframed = effect.keyframes?.contains {
                                            $0.property == parameter.key && $0.frame == currentFrame
                                        } ?? false
                                        Button {
                                            togglePackageKeyframe(effect.id, parameter: parameter, package: package, atFrame: currentFrame)
                                        } label: {
                                            Image(systemName: isKeyframed ? "diamond.fill" : "diamond")
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(isKeyframed ? AetherTheme.accent : AetherTheme.secondaryText)
                                                .frame(width: 30, height: 34)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(isKeyframed ? "Remove parameter keyframe" : "Add parameter keyframe")
                                    }
                                }
                            }
                            if package.manifest.parameters.isEmpty {
                                Text("This package has no adjustable parameters.")
                                    .font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    } else {
                        Text("This package version is not installed. Reinstall the required package to render this effect.")
                            .font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(16)
            }
        }
    }

    @ViewBuilder
    private func typedPackageParameterSections(
        _ parameters: [EffectPackageTypedParameter],
        effect: TimelinePackageEffect,
        package: CompiledEffectPackage
    ) -> some View {
        let evaluated = EffectShaderABIV2.evaluatedValues(
            definitions: parameters,
            baseValues: effect.typedParameters ?? [:],
            keyframes: effect.keyframes ?? [],
            atFrame: currentFrame
        )
        let currentValues: [String: EffectParameterValue] = Dictionary(
            uniqueKeysWithValues: parameters.compactMap { parameter -> (String, EffectParameterValue)? in
                guard let value = evaluated[parameter.key] ?? parameter.defaultValue else { return nil }
                return (parameter.key, value)
            }
        )
        let visibleParameters = parameters.filter { parameter in
            guard let condition = parameter.visibleWhen,
                  let value = currentValues[condition.parameter] else { return parameter.visibleWhen == nil }
            if let equals = condition.equals { return value.string == equals }
            if let isEnabled = condition.isEnabled { return value.boolean == isEnabled }
            return false
        }
        let groups = Dictionary(grouping: visibleParameters, by: { ($0.group?.isEmpty == false ? $0.group! : "General") })
        let groupOrder = visibleParameters.reduce(into: [String]()) { order, parameter in
            let group = parameter.group?.isEmpty == false ? parameter.group! : "General"
            if !order.contains(group) { order.append(group) }
        }
        VStack(alignment: .leading, spacing: 14) {
            ForEach(groupOrder, id: \.self) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        if collapsedTypedGroups.contains(group) {
                            collapsedTypedGroups.remove(group)
                        } else {
                            collapsedTypedGroups.insert(group)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Text(group.uppercased())
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .tracking(1)
                                .foregroundStyle(AetherTheme.accent)
                            Spacer()
                            Image(systemName: collapsedTypedGroups.contains(group) ? "chevron.right" : "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if !collapsedTypedGroups.contains(group) {
                        let groupParameters = groups[group] ?? []
                        if groupParameters.count == 3,
                           groupParameters.allSatisfy({ $0.type == .float }),
                           ["Shadows", "Midtones", "Highlights"].contains(group) {
                            let red = currentValues[groupParameters[0].key]?.components?.first ?? 0
                            let green = currentValues[groupParameters[1].key]?.components?.first ?? 0
                            let blue = currentValues[groupParameters[2].key]?.components?.first ?? 0
                            AetherColorBalanceWheel(title: group, red: red, green: green, blue: blue) { nextRed, nextGreen, nextBlue in
                                setTypedPackageParameters(
                                    effect.id,
                                    parameters: groupParameters,
                                    values: [
                                        groupParameters[0].key: .float(nextRed),
                                        groupParameters[1].key: .float(nextGreen),
                                        groupParameters[2].key: .float(nextBlue)
                                    ],
                                    atFrame: currentFrame
                                )
                            }
                        } else {
                            ForEach(groupParameters) { parameter in
                                typedPackageParameterControl(parameter, effect: effect, package: package)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func typedPackageParameterControl(
        _ parameter: EffectPackageTypedParameter,
        effect: TimelinePackageEffect,
        package: CompiledEffectPackage
    ) -> some View {
        let evaluated = EffectShaderABIV2.evaluatedValues(
            definitions: package.manifest.typedParameters ?? [],
            baseValues: effect.typedParameters ?? [:],
            keyframes: effect.keyframes ?? [],
            atFrame: currentFrame
        )
        let current = evaluated[parameter.key] ?? parameter.defaultValue
        VStack(alignment: .leading, spacing: 8) {
            Group {
                switch parameter.type {
                case .group:
                    Text(parameter.title.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(AetherTheme.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 5)
                case .button:
                    Button {
                        updatePackage(effect.id) { instance in
                            var values = instance.typedParameters ?? [:]
                            let groupKeys = Set((package.manifest.typedParameters ?? [])
                                .filter { $0.group == parameter.group }
                                .map(\.key))
                            for item in package.manifest.typedParameters ?? [] where groupKeys.contains(item.key) {
                                if let value = item.defaultValue { values[item.key] = value }
                            }
                            instance.typedParameters = values
                            instance.keyframes = instance.keyframes?.filter { !groupKeys.contains($0.property) }
                        }
                    } label: {
                        Label(parameter.title, systemImage: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                            .frame(maxWidth: .infinity)
                            .padding(11)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                case .float, .angle, .integer:
                    let fallback = current?.components?.first ?? Double(current?.integer ?? 0)
                    let lower = parameter.minimum ?? (fallback - 100)
                    let upper = parameter.maximum ?? (fallback + 100)
                    let definition = EffectParameterDefinition(
                        key: parameter.key,
                        title: parameter.title,
                        range: min(lower, upper - 0.0001)...max(upper, lower + 0.0001),
                        step: parameter.step ?? (parameter.type == .integer ? 1 : 0.01),
                        suffix: parameter.unit ?? (parameter.type == .angle ? "°" : "")
                    )
                    EffectParameterControl(parameter: definition, value: fallback) { value in
                        let typed: EffectParameterValue = parameter.type == .integer
                            ? .integer(Int(value.rounded()))
                            : parameter.type == .angle ? .angle(value) : .float(value)
                        setTypedPackageParameter(effect.id, parameter: parameter, value: typed, atFrame: currentFrame)
                    }
                case .boolean:
                    Toggle(parameter.title, isOn: Binding(
                        get: { current?.boolean ?? false },
                        set: { setTypedPackageParameter(effect.id, parameter: parameter, value: .boolean($0), atFrame: currentFrame) }
                    ))
                    .font(.system(size: 11, weight: .semibold))
                    .toggleStyle(AetherEffectToggleStyle())
                    .padding(12)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                case .enumeration:
                    let options = parameter.options ?? []
                    if options.count == 2 {
                        Picker(parameter.title, selection: Binding(
                            get: { current?.string ?? options.first?.id ?? "" },
                            set: { setTypedPackageParameter(effect.id, parameter: parameter, value: .enumeration($0), atFrame: currentFrame) }
                        )) {
                            ForEach(options) { option in
                                Text(option.title).tag(option.id)
                            }
                        }
                        .pickerStyle(.segmented)
                        .tint(AetherTheme.accent)
                    } else {
                        Picker(parameter.title, selection: Binding(
                            get: { current?.string ?? options.first?.id ?? "" },
                            set: { setTypedPackageParameter(effect.id, parameter: parameter, value: .enumeration($0), atFrame: currentFrame) }
                        )) {
                            ForEach(options) { option in
                                Text(option.title).tag(option.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(AetherTheme.accent)
                        .padding(10)
                        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                    }
                case .color:
                    let components = current?.components ?? [1, 1, 1, 1]
                    let selectedColor = Color(
                        .sRGB,
                        red: components[0],
                        green: components[1],
                        blue: components[2],
                        opacity: components[3]
                    )
                    AetherEffectColorWheel(title: parameter.title, color: selectedColor) { color in
                        let uiColor = UIColor(color)
                        var red: CGFloat = 1, green: CGFloat = 1, blue: CGFloat = 1, alpha: CGFloat = 1
                        uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
                        setTypedPackageParameter(
                            effect.id,
                            parameter: parameter,
                            value: .color(Double(red), Double(green), Double(blue), Double(alpha)),
                            atFrame: currentFrame
                        )
                    }
                    .padding(12)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                case .point, .point3D:
                    let components = current?.components ?? (parameter.type == .point ? [0, 0] : [0, 0, 0])
                    HStack(spacing: 8) {
                        Text(parameter.title).font(.system(size: 10, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                        ForEach(components.indices, id: \.self) { index in
                            TextField(["X", "Y", "Z"][index], value: Binding(
                                get: { (current?.components ?? components)[index] },
                                set: { value in
                                    var next = current?.components ?? components
                                    next[index] = value
                                    let typed = parameter.type == .point ? EffectParameterValue.point(next[0], next[1]) : EffectParameterValue.point3D(next[0], next[1], next[2])
                                    setTypedPackageParameter(effect.id, parameter: parameter, value: typed, atFrame: currentFrame)
                                }
                            ), format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(10)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                case .path:
                    AetherCurveEditor(title: parameter.title, points: current?.points ?? []) { next in
                        setTypedPackageParameter(
                            effect.id,
                            parameter: parameter,
                            value: .path(next),
                            atFrame: currentFrame
                        )
                    }
                    .padding(12)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                case .layer:
                    Picker(parameter.title, selection: Binding(
                        get: { current?.string ?? "" },
                        set: { setTypedPackageParameter(effect.id, parameter: parameter, value: .layer($0.isEmpty ? nil : $0), atFrame: currentFrame) }
                    )) {
                        Text("None").tag("")
                        ForEach(availableLayers) { layer in
                            Text(layer.name).tag(layer.id.uuidString)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(AetherTheme.accent)
                    .padding(10)
                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            if parameter.supportsAnimation && parameter.type != .layer && parameter.type != .group && parameter.type != .button {
                HStack {
                    Spacer()
                    Button {
                        toggleTypedPackageKeyframe(effect, parameter: parameter, package: package, atFrame: currentFrame)
                    } label: {
                        Label(
                            effect.keyframes?.contains(where: { $0.property == parameter.key && $0.frame == currentFrame }) == true ? "Keyframed" : "Add Keyframe",
                            systemImage: effect.keyframes?.contains(where: { $0.property == parameter.key && $0.frame == currentFrame }) == true ? "diamond.fill" : "diamond"
                        )
                        .font(.system(size: 9, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .tint(AetherTheme.accent)
                }
            }
        }
    }

    private func typedKeyframeComponents(_ value: EffectParameterValue, parameter: EffectPackageTypedParameter) -> [Double] {
        switch parameter.type {
        case .float, .angle, .color, .point, .point3D:
            return value.components ?? []
        case .integer:
            return [Double(value.integer ?? 0)]
        case .boolean:
            return [value.boolean == true ? 1 : 0]
        case .enumeration:
            guard let index = parameter.options?.firstIndex(where: { $0.id == value.string }) else { return [] }
            return [Double(index)]
        case .path:
            return (value.points ?? []).flatMap { $0 }
        case .layer, .group, .button:
            return []
        }
    }

    private func setTypedPackageParameter(
        _ id: UUID,
        parameter: EffectPackageTypedParameter,
        value: EffectParameterValue,
        atFrame frame: Int
    ) {
        updatePackage(id) { effect in
            if parameter.supportsAnimation, effect.keyframes?.contains(where: { $0.property == parameter.key }) == true {
                let components = typedKeyframeComponents(value, parameter: parameter)
                guard !components.isEmpty else { return }
                let discrete = parameter.type == .boolean || parameter.type == .enumeration
                effect.keyframes = TimelineGraphEngine.addKeyframe(
                    effect.keyframes ?? [],
                    property: parameter.key,
                    frame: frame,
                    values: components,
                    interpolation: parameter.interpolation ?? (discrete ? .hold : .linear)
                )
            } else {
                var values = effect.typedParameters ?? [:]
                values[parameter.key] = value
                effect.typedParameters = values
            }
        }
    }

    private func swapTintColors(_ id: UUID) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        updatePackage(id) { effect in
            var values = effect.typedParameters ?? [:]
            let black = values["mapBlackTo"] ?? .color(0, 0, 0, 1)
            let white = values["mapWhiteTo"] ?? .color(1, 1, 1, 1)
            values["mapBlackTo"] = white
            values["mapWhiteTo"] = black
            effect.typedParameters = values

            if var keyframes = effect.keyframes {
                for index in keyframes.indices {
                    if keyframes[index].property == "mapBlackTo" {
                        keyframes[index].property = "mapWhiteTo"
                    } else if keyframes[index].property == "mapWhiteTo" {
                        keyframes[index].property = "mapBlackTo"
                    }
                }
                effect.keyframes = keyframes
            }
        }
    }

    private func setTypedPackageParameters(
        _ id: UUID,
        parameters: [EffectPackageTypedParameter],
        values: [String: EffectParameterValue],
        atFrame frame: Int
    ) {
        let definitions = Dictionary(uniqueKeysWithValues: parameters.map { ($0.key, $0) })
        updatePackage(id) { effect in
            var baseValues = effect.typedParameters ?? [:]
            var keyframes = effect.keyframes ?? []
            for (key, value) in values {
                guard let definition = definitions[key] else { continue }
                if definition.supportsAnimation,
                   keyframes.contains(where: { $0.property == key }) {
                    let components = typedKeyframeComponents(value, parameter: definition)
                    guard !components.isEmpty else { continue }
                    let discrete = definition.type == .boolean || definition.type == .enumeration
                    keyframes = TimelineGraphEngine.addKeyframe(
                        keyframes,
                        property: key,
                        frame: frame,
                        values: components,
                        interpolation: definition.interpolation ?? (discrete ? .hold : .linear)
                    )
                } else {
                    baseValues[key] = value
                }
            }
            effect.typedParameters = baseValues
            effect.keyframes = keyframes
        }
    }

    private func toggleTypedPackageKeyframe(
        _ effect: TimelinePackageEffect,
        parameter: EffectPackageTypedParameter,
        package: CompiledEffectPackage,
        atFrame frame: Int
    ) {
        updatePackage(effect.id) { instance in
            var keyframes = instance.keyframes ?? []
            if let index = keyframes.firstIndex(where: { $0.property == parameter.key && $0.frame == frame }) {
                keyframes.remove(at: index)
            } else {
                let evaluated = EffectShaderABIV2.evaluatedValues(
                    definitions: package.manifest.typedParameters ?? [],
                    baseValues: instance.typedParameters ?? [:],
                    keyframes: keyframes,
                    atFrame: frame
                )
                let value = evaluated[parameter.key] ?? parameter.defaultValue
                guard let value else { return }
                let components = typedKeyframeComponents(value, parameter: parameter)
                guard !components.isEmpty else { return }
                let discrete = parameter.type == .boolean || parameter.type == .enumeration
                keyframes = TimelineGraphEngine.addKeyframe(
                    keyframes,
                    property: parameter.key,
                    frame: frame,
                    values: components,
                    interpolation: parameter.interpolation ?? (discrete ? .hold : .linear)
                )
            }
            instance.keyframes = keyframes.isEmpty ? nil : keyframes
        }
    }

    private func setPackageParameter(
        _ id: UUID,
        parameter: EffectPackageParameter,
        value: Double,
        atFrame frame: Int
    ) {
        updatePackage(id) { effect in
            let hasAnimation = effect.keyframes?.contains { $0.property == parameter.key } ?? false
            if parameter.supportsAnimation && hasAnimation {
                effect.keyframes = TimelineGraphEngine.addKeyframe(
                    effect.keyframes ?? [],
                    property: parameter.key,
                    frame: frame,
                    values: [value]
                )
            } else {
                effect.parameters[parameter.key] = value
            }
        }
    }

    private func togglePackageKeyframe(
        _ id: UUID,
        parameter: EffectPackageParameter,
        package: CompiledEffectPackage,
        atFrame frame: Int
    ) {
        updatePackage(id) { effect in
            var keyframes = effect.keyframes ?? []
            if let index = keyframes.firstIndex(where: { $0.property == parameter.key && $0.frame == frame }) {
                keyframes.remove(at: index)
            } else {
                let current = EffectParameterEvaluator.evaluate(
                    definitions: package.manifest.parameters,
                    baseValues: effect.parameters,
                    keyframes: keyframes,
                    atFrame: frame
                )[parameter.key] ?? parameter.defaultValue
                keyframes = TimelineGraphEngine.addKeyframe(
                    keyframes,
                    property: parameter.key,
                    frame: frame,
                    values: [current]
                )
            }
            effect.keyframes = keyframes.isEmpty ? nil : keyframes
        }
    }

    private func updatePackage(_ id: UUID, _ mutation: (inout TimelinePackageEffect) -> Void) {
        guard let index = packageStack.firstIndex(where: { $0.id == id }) else { return }
        mutation(&packageStack[index])
        commitPackages()
    }

    private func commitPackages() {
        onPackageChange(packageStack)
    }

    private func loadInstalledPackages() {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                let service = try EffectPackageService()
                let packages = try service.installedPackages()
                return (packages, service.lastLoadDiagnostics)
            }
            DispatchQueue.main.async {
                switch result {
                case .success(let loaded):
                    let encoder = JSONEncoder()
                    let previousLibrary = Set(installedPackages.map { package in
                        let manifest = (try? encoder.encode(package.manifest)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
                        return "\(manifest)#\(package.shaderDigest)"
                    })
                    let nextLibrary = Set(loaded.0.map { package in
                        let manifest = (try? encoder.encode(package.manifest)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
                        return "\(manifest)#\(package.shaderDigest)"
                    })
                    installedPackages = loaded.0
                    if previousLibrary != nextLibrary {
                        onPackageLibraryChanged()
                    }
                    packageLoadDiagnostics = loaded.1
                    packageLoadError = nil
                    migrateLegacyEffectsToPackages()
                case .failure(let error):
                    installedPackages = []
                    packageLoadDiagnostics = []
                    packageLoadError = error.localizedDescription
                }
                packageRevision += 1
            }
        }
    }

    private func migrateLegacyEffectsToPackages() {
        guard !stack.isEmpty, !installedPackages.isEmpty else { return }
        let migrated = stack.compactMap { effect -> TimelinePackageEffect? in
            guard let package = installedPackages.first(where: { $0.manifest.id == effect.kind.builtInPackageID }) else {
                return nil
            }
            let typedParameters: [String: EffectParameterValue]?
            if effect.kind == .radialBlur {
                // The legacy Core Image implementation used Zoom Blur.
                typedParameters = ["type": .enumeration("zoom")]
            } else {
                typedParameters = nil
            }
            return TimelinePackageEffect(
                id: effect.id,
                packageID: package.manifest.id,
                packageVersion: package.manifest.version,
                isEnabled: effect.isEnabled,
                parameters: effect.parameters,
                typedParameters: typedParameters
            )
        }
        guard migrated.count == stack.count else { return }
        packageStack = migrated + packageStack
        stack = []
        commit()
        commitPackages()
    }

    private func update(_ id: UUID, _ mutation: (inout TimelineEffect) -> Void) {
        guard let index = stack.firstIndex(where: { $0.id == id }) else { return }
        mutation(&stack[index])
        commit()
    }

    private func commit() {
        onChange(stack)
    }

    private func loadPresets() -> [SavedEffectStack] {
        guard let data = UserDefaults.standard.data(forKey: "aether.effects.savedStacks"),
              let values = try? JSONDecoder().decode([SavedEffectStack].self, from: data) else { return [] }
        return values
    }

    private func savePreset() {
        let name = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !stack.isEmpty else { return }
        let effectsToSave = presetEffectsToSave ?? stack
        guard !effectsToSave.isEmpty else { return }
        savedPresets.append(SavedEffectStack(id: UUID(), name: name, effects: effectsToSave))
        presetEffectsToSave = nil
        if let data = try? JSONEncoder().encode(savedPresets) {
            UserDefaults.standard.set(data, forKey: "aether.effects.savedStacks")
        }
    }
}

private struct SavedEffectStack: Codable, Identifiable {
    var id: UUID
    var name: String
    var effects: [TimelineEffect]
}

private struct EffectLibraryPanel: View {
    let packages: [CompiledEffectPackage]
    let onAdd: (CompiledEffectPackage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var selectedCategory: String?

    private var categories: [String] {
        let available = Set(packages.map { $0.manifest.category })
        let adobeOrder = [
            "3D Channel", "Audio", "Blur & Sharpen", "Channel", "CINEMA 4D",
            "Color Correction", "Distort", "Generate", "Immersive Video", "Keying",
            "Matte", "Noise & Grain", "Obsolete", "Perspective", "Simulation",
            "Stylize", "Text", "Time", "Transition", "Utility"
        ]
        let standard = adobeOrder.filter { available.contains($0) }
        let custom = available.subtracting(adobeOrder).sorted()
        return standard + custom
    }

    private var filtered: [CompiledEffectPackage] {
        packages.filter { package in
            let manifest = package.manifest
            let matchesCategory = selectedCategory == nil || manifest.category == selectedCategory
            let matchesSearch = search.isEmpty
                || manifest.name.localizedCaseInsensitiveContains(search)
                || manifest.category.localizedCaseInsensitiveContains(search)
                || manifest.description.localizedCaseInsensitiveContains(search)
            return matchesCategory && matchesSearch
        }
        .sorted {
            $0.manifest.name.localizedStandardCompare($1.manifest.name) == .orderedAscending
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(title: "All", selected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(categories, id: \.self) { category in
                            categoryChip(title: category, selected: selectedCategory == category) {
                                selectedCategory = category
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }

                if filtered.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "shippingbox")
                            .font(.system(size: 24))
                            .foregroundStyle(AetherTheme.secondaryText)
                        Text(packages.isEmpty ? "No effects installed" : "No matching effects")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                        Text(packages.isEmpty
                             ? "Add an .aethereffect package or bundle one in AetherEffects."
                             : "Try another category or search term.")
                            .font(.system(size: 10))
                            .foregroundStyle(AetherTheme.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(24)
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10)], spacing: 10) {
                            ForEach(filtered, id: \.manifest.id) { package in
                                Button {
                                    onAdd(package)
                                    dismiss()
                                } label: {
                                    VStack(alignment: .leading, spacing: 10) {
                                        HStack {
                                            Image(systemName: categorySymbol(package.manifest.category))
                                                .font(.system(size: 17, weight: .semibold))
                                                .foregroundStyle(AetherTheme.accent)
                                                .frame(width: 38, height: 38)
                                                .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 11))
                                            Spacer()
                                            Image(systemName: "plus.circle.fill")
                                                .font(.system(size: 18))
                                                .foregroundStyle(AetherTheme.accent)
                                        }
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(package.manifest.name)
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(AetherTheme.primaryText)
                                                .lineLimit(2)
                                            Text(package.manifest.category.uppercased())
                                                .font(.system(size: 8, weight: .medium, design: .monospaced))
                                                .foregroundStyle(AetherTheme.accent)
                                            Text(package.manifest.description.isEmpty ? "GPU effect package" : package.manifest.description)
                                                .font(.system(size: 9))
                                                .foregroundStyle(AetherTheme.secondaryText)
                                                .lineLimit(3)
                                            Text("v\(package.manifest.version)")
                                                .font(.system(size: 8, design: .monospaced))
                                                .foregroundStyle(AetherTheme.subtleText)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(12)
                                    .frame(maxWidth: .infinity, minHeight: 154, alignment: .topLeading)
                                    .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(AetherTheme.separator, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Add \(package.manifest.name)")
                            }
                        }
                        .padding(14)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .background(AetherTheme.background)
            .searchable(text: $search, prompt: "Search effects")
            .navigationTitle("Effect Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }

    private func categorySymbol(_ category: String) -> String {
        switch category {
        case "Blur & Sharpen": return "drop.halffull"
        case "Channel": return "circle.lefthalf.filled"
        case "Color Correction": return "slider.horizontal.3"
        case "Distort": return "waveform.path"
        case "Generate": return "sparkles.rectangle.stack"
        case "Keying": return "person.crop.rectangle"
        case "Matte": return "square.dashed"
        case "Noise & Grain": return "circle.dotted"
        case "Perspective": return "camera.aperture"
        case "Simulation": return "water.waves"
        case "Stylize": return "sparkles"
        case "Time": return "clock"
        case "Transition": return "arrow.left.arrow.right"
        default: return "shippingbox"
        }
    }

    private func categoryChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(selected ? AetherTheme.background : AetherTheme.primaryText)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(selected ? AetherTheme.accent : AetherTheme.surface, in: Capsule())
                .overlay(Capsule().stroke(selected ? AetherTheme.accent : AetherTheme.separator, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct SavedEffectStacksPanel: View {
    let presets: [SavedEffectStack]
    let onSelect: (SavedEffectStack) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                ForEach(presets) { preset in
                    Button { onSelect(preset) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(preset.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                            Text(preset.effects.map { $0.kind.title }.joined(separator: "  ·  "))
                                .font(.system(size: 9)).foregroundStyle(AetherTheme.secondaryText).lineLimit(2)
                        }
                    }
                    .listRowBackground(AetherTheme.surface)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AetherTheme.background)
            .navigationTitle("My Effects")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}

private struct EffectParameterControl: View {
    let parameter: EffectParameterDefinition
    let value: Double
    let onChange: (Double) -> Void
    @State private var editingValue: Double = 0
    @State private var dragStartValue: Double = 0
    @State private var isDragging = false
    @State private var lastHapticStep: Int?

    private var rangeSpan: Double { max(parameter.range.upperBound - parameter.range.lowerBound, 0.0001) }
    private var valuePrecision: Int {
        if parameter.step >= 1 { return 0 }
        if parameter.step >= 0.1 { return 1 }
        if parameter.step >= 0.01 { return 2 }
        if parameter.step >= 0.001 { return 3 }
        return 4
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(parameter.title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.7)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                TextField("0", value: $editingValue, format: .number.precision(.fractionLength(0...valuePrecision)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(AetherTheme.accent)
                    .frame(width: 82)
                    .onSubmit { commitValue() }
            }

            GeometryReader { geometry in
                let width = max(geometry.size.width, 1)
                Canvas { context, size in
                    let center = size.width / 2
                    for index in -24...24 {
                        let x = center + CGFloat(index) * 6
                        let major = index.isMultiple(of: 5)
                        let height: CGFloat = major ? 15 : 7
                        var tick = Path()
                        tick.move(to: CGPoint(x: x, y: size.height - height))
                        tick.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(tick, with: .color(major ? AetherTheme.secondaryText : AetherTheme.separator), lineWidth: 1)
                    }
                }
                .overlay {
                    Rectangle().fill(AetherTheme.accent).frame(width: 2, height: 24)
                        .shadow(color: AetherTheme.accent.opacity(0.35), radius: 4)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            if !isDragging {
                                dragStartValue = editingValue
                                lastHapticStep = nil
                                isDragging = true
                            }
                            let sensitivity = rangeSpan * 0.42 / width
                            let raw = dragStartValue + Double(gesture.translation.width) * sensitivity
                            let lowerBound = parameter.range.lowerBound
                            let snapped = lowerBound + ((raw - lowerBound) / parameter.step).rounded() * parameter.step
                            let bounded = min(max(snapped, lowerBound), parameter.range.upperBound)
                            let stepIndex = Int(((bounded - parameter.range.lowerBound) / parameter.step).rounded())
                            if lastHapticStep != stepIndex {
                                UISelectionFeedbackGenerator().selectionChanged()
                                lastHapticStep = stepIndex
                            }
                            editingValue = bounded
                            onChange(bounded)
                        }
                        .onEnded { _ in
                            isDragging = false
                            commitValue()
                        }
                )
            }
            .frame(height: 26)
            Text("\(String(format: "%.(valuePrecision)f", parameter.range.lowerBound))\(parameter.suffix)  ·  Drag to adjust  ·  \(String(format: "%.(valuePrecision)f", parameter.range.upperBound))\(parameter.suffix)")
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(AetherTheme.subtleText)
        }
        .onAppear { editingValue = value }
        .onChange(of: value) { editingValue = $0 }
        .padding(12)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func commitValue() {
        let lowerBound = parameter.range.lowerBound
        let snapped = lowerBound + ((editingValue - lowerBound) / parameter.step).rounded() * parameter.step
        editingValue = min(max(snapped, lowerBound), parameter.range.upperBound)
        onChange(editingValue)
    }
}


private struct AetherEffectToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.wrappedValue.toggle()
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        } label: {
            HStack(spacing: 12) {
                configuration.label
                    .foregroundStyle(AetherTheme.primaryText)
                Spacer()
                Capsule()
                    .fill(configuration.isOn.wrappedValue ? AetherTheme.accent : AetherTheme.separator)
                    .frame(width: 42, height: 24)
                    .overlay(alignment: configuration.isOn.wrappedValue ? .trailing : .leading) {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 18, height: 18)
                            .padding(3)
                    }
                    .animation(.easeOut(duration: 0.16), value: configuration.isOn.wrappedValue)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(configuration.isOn.wrappedValue ? .isSelected : [])
        .accessibilityValue(configuration.isOn.wrappedValue ? "On" : "Off")
    }
}

private struct AetherEffectColorWheel: View {
    let title: String
    let color: Color
    let onChange: (Color) -> Void

    private var hsb: (hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 1
        var alpha: CGFloat = 1
        UIColor(color).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return (hue, saturation, brightness)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.7)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Circle().fill(color).frame(width: 18, height: 18)
                    .overlay(Circle().stroke(AetherTheme.separator, lineWidth: 1))
            }
            GeometryReader { geometry in
                let diameter = min(geometry.size.width, geometry.size.height)
                let radius = max(diameter / 2 - 8, 1)
                let wheelCenter = CGPoint(x: diameter / 2, y: diameter / 2)
                let gestureCenter = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
                let markerAngle = hsb.hue * 2 * .pi
                let markerDistance = radius * hsb.saturation
                ZStack {
                    Circle().fill(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                .red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink, .red
                            ]),
                            center: .center
                        )
                    )
                    Circle().fill(
                        RadialGradient(
                            gradient: Gradient(colors: [.white.opacity(0.98), .clear]),
                            center: .center,
                            startRadius: 0,
                            endRadius: radius
                        )
                    )
                    Circle().stroke(Color.white.opacity(0.22), lineWidth: 1)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(Color.black.opacity(0.8), lineWidth: 2))
                        .position(
                            x: wheelCenter.x + cos(markerAngle) * markerDistance,
                            y: wheelCenter.y + sin(markerAngle) * markerDistance
                        )
                }
                .frame(width: diameter, height: diameter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { gesture in
                            let dx = gesture.location.x - gestureCenter.x
                            let dy = gesture.location.y - gestureCenter.y
                            let distance = min(hypot(dx, dy), radius)
                            let hue = (atan2(dy, dx) / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
                            let saturation = distance / radius
                            onChange(Color(
                                hue: Double(hue),
                                saturation: Double(saturation),
                                brightness: Double(hsb.brightness),
                                opacity: 1
                            ))
                        }
                )
            }
            .frame(height: 142)
        }
    }
}

private struct AetherColorBalanceWheel: View {
    let title: String
    let red: Double
    let green: Double
    let blue: Double
    let onChange: (Double, Double, Double) -> Void

    var body: some View {
        let wheelX = red
        let wheelY = (green - blue) / sqrt(3)
        let angle = atan2(wheelY, wheelX)
        let hue = (angle / (2 * Double.pi) + 1).truncatingRemainder(dividingBy: 1)
        let strength = min(sqrt(wheelX * wheelX + wheelY * wheelY) / 100, 1)
        let initialColor = Color(hue: hue, saturation: strength, brightness: 0.5, opacity: 1)
        VStack(alignment: .leading, spacing: 8) {
            AetherEffectColorWheel(title: title, color: initialColor) { color in
                var hue: CGFloat = 0
                var saturation: CGFloat = 0
                var brightness: CGFloat = 1
                var alpha: CGFloat = 1
                UIColor(color).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
                let angle = Double(hue) * 2 * Double.pi
                let strength = Double(saturation) * 100
                onChange(
                    cos(angle) * strength,
                    cos(angle - 2 * Double.pi / 3) * strength,
                    cos(angle + 2 * Double.pi / 3) * strength
                )
            }
            HStack(spacing: 12) {
                Text("R \(Int(red.rounded()))")
                Text("G \(Int(green.rounded()))")
                Text("B \(Int(blue.rounded()))")
            }
            .font(.system(size: 8, weight: .semibold, design: .monospaced))
            .foregroundStyle(AetherTheme.secondaryText)
        }
    }
}

private struct AetherCurveEditor: View {
    let title: String
    let points: [[Double]]
    let onChange: ([[Double]]) -> Void
    @State private var activePoint: Int?
    @State private var curveTool: CurveTool = .bezier
    @State private var pencilDraft: [[Double]]?

    private enum CurveTool: Equatable {
        case bezier
        case pencil
    }

    private var editablePoints: [[Double]] {
        guard points.count >= 2, points.allSatisfy({ $0.count >= 2 }) else {
            return [[0, 0], [1, 1]]
        }
        return points
    }

    private func screenPoint(_ point: [Double], in size: CGSize) -> CGPoint {
        CGPoint(
            x: CGFloat(min(max(point[0], 0), 1)) * size.width,
            y: (1 - CGFloat(min(max(point[1], 0), 1))) * size.height
        )
    }

    private func curveToolButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(selected ? AetherTheme.accent : AetherTheme.secondaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(selected ? AetherTheme.accent.opacity(0.12) : AetherTheme.elevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func smoothCurve() {
        var next = editablePoints
        guard next.count > 2 else { return }
        let original = next
        for index in 1..<(next.count - 1) {
            next[index][1] = (original[index - 1][1] + original[index][1] * 2 + original[index + 1][1]) / 4
        }
        onChange(next)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.7)
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Text("CURVE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.accent)
            }
            HStack(spacing: 7) {
                curveToolButton("Bezier", selected: curveTool == .bezier) {
                    curveTool = .bezier
                    pencilDraft = nil
                }
                curveToolButton("Pencil", selected: curveTool == .pencil) {
                    curveTool = .pencil
                    pencilDraft = nil
                }
                Spacer()
                Button("Smooth", action: smoothCurve)
                    .font(.system(size: 8, weight: .semibold))
                    .tint(AetherTheme.accent)
            }
            GeometryReader { geometry in
                let size = geometry.size
                Canvas { context, canvasSize in
                    for index in 0...4 {
                        let fraction = CGFloat(index) / 4
                        var grid = Path()
                        grid.move(to: CGPoint(x: fraction * canvasSize.width, y: 0))
                        grid.addLine(to: CGPoint(x: fraction * canvasSize.width, y: canvasSize.height))
                        grid.move(to: CGPoint(x: 0, y: fraction * canvasSize.height))
                        grid.addLine(to: CGPoint(x: canvasSize.width, y: fraction * canvasSize.height))
                        context.stroke(grid, with: .color(AetherTheme.separator), lineWidth: 0.7)
                    }

                    let values = editablePoints
                    var curve = Path()
                    if let first = values.first {
                        curve.move(to: screenPoint(first, in: canvasSize))
                    }
                    if values.count > 1 {
                        for index in 1..<values.count {
                            let previous = values[index - 1]
                            let current = values[index]
                            let before = index > 1 ? values[index - 2] : previous
                            let after = index + 1 < values.count ? values[index + 1] : current
                            let dx = max(current[0] - previous[0], 0.00001)
                            let startSlope = (current[1] - before[1]) / max(current[0] - before[0], 0.00001)
                            let endSlope = (after[1] - previous[1]) / max(after[0] - previous[0], 0.00001)
                            let controlOne = [previous[0] + dx / 3, previous[1] + startSlope * dx / 3]
                            let controlTwo = [current[0] - dx / 3, current[1] - endSlope * dx / 3]
                            curve.addCurve(
                                to: screenPoint(current, in: canvasSize),
                                control1: screenPoint(controlOne, in: canvasSize),
                                control2: screenPoint(controlTwo, in: canvasSize)
                            )
                        }
                    }
                    context.stroke(curve, with: .color(AetherTheme.accent), lineWidth: 2)
                    for point in values {
                        let location = screenPoint(point, in: canvasSize)
                        let marker = CGRect(x: location.x - 5, y: location.y - 5, width: 10, height: 10)
                        context.fill(Path(ellipseIn: marker), with: .color(AetherTheme.primaryText))
                        context.stroke(Path(ellipseIn: marker), with: .color(AetherTheme.accent), lineWidth: 1.5)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let x = min(max(Double(gesture.location.x / max(size.width, 1)), 0), 1)
                            let y = min(max(1 - Double(gesture.location.y / max(size.height, 1)), 0), 1)
                            if curveTool == .pencil {
                                guard x > 0.001, x < 0.999 else { return }
                                var next = pencilDraft ?? [[0, 0], [1, 1]]
                                let nearest = next.indices.dropFirst().dropLast().min {
                                    abs(next[$0][0] - x) < abs(next[$1][0] - x)
                                }
                                if let nearest, abs(next[nearest][0] - x) < 0.015 {
                                    next[nearest][1] = y
                                } else if next.count < EffectShaderABIv2.maximumPathPoints {
                                    let insertionIndex = next.firstIndex(where: { $0[0] > x }) ?? (next.count - 1)
                                    next.insert([x, y], at: insertionIndex)
                                }
                                pencilDraft = next
                                onChange(next)
                                return
                            }

                            let current = editablePoints
                            if activePoint == nil {
                                activePoint = current.indices.min { lhs, rhs in
                                    let left = screenPoint(current[lhs], in: size)
                                    let right = screenPoint(current[rhs], in: size)
                                    return hypot(left.x - gesture.location.x, left.y - gesture.location.y)
                                        < hypot(right.x - gesture.location.x, right.y - gesture.location.y)
                                }
                            }
                            guard let index = activePoint, current.indices.contains(index) else { return }
                            var next = current
                            if index == 0 {
                                next[index][0] = 0
                            } else if index == next.count - 1 {
                                next[index][0] = 1
                            } else {
                                let minimumX = next[index - 1][0] + 0.001
                                let maximumX = next[index + 1][0] - 0.001
                                next[index][0] = min(max(x, minimumX), maximumX)
                            }
                            next[index][1] = y
                            onChange(next)
                        }
                        .onEnded { _ in
                            activePoint = nil
                            if curveTool == .pencil { pencilDraft = nil }
                        }
                )
            }
            .frame(height: 132)
            .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 9))

            HStack(spacing: 14) {
                Button("Reset") {
                    onChange([[0, 0], [1, 1]])
                    pencilDraft = nil
                }
                Spacer()
                Button("Add Point") {
                    var next = editablePoints
                    let insertionIndex = next.count - 1
                    let previous = next[insertionIndex - 1]
                    let last = next[insertionIndex]
                    next.insert([(previous[0] + last[0]) / 2, (previous[1] + last[1]) / 2], at: insertionIndex)
                    onChange(next)
                }
                .disabled(editablePoints.count >= EffectShaderABIV2.maximumPathPoints)
                Button("Remove") {
                    var next = editablePoints
                    next.remove(at: next.count - 2)
                    onChange(next)
                }
                .disabled(editablePoints.count <= 2)
            }
            .font(.system(size: 9, weight: .semibold))
            .tint(AetherTheme.accent)
            Text(curveTool == .bezier
                 ? "Bezier mode edits control points. Pencil mode draws a curve freehand."
                 : "Draw left-to-right to add freehand curve points. Changes apply while dragging.")
                .font(.system(size: 8))
                .foregroundStyle(AetherTheme.subtleText)
        }
    }
}

private final class EffectPreviewModel: ObservableObject {
    @Published var processed: UIImage?
    @Published private(set) var processedIdentity = "default"
    private let renderer = MetalEffectRenderer()
    private let revisionLock = NSLock()
    private let renderQueue = DispatchQueue(label: "com.aether.editor.effect-preview", qos: .userInitiated)
    private var revision = 0
    private var pendingRender: DispatchWorkItem?

    func render(
        _ effects: [TimelineEffect],
        packageEffects: [TimelinePackageEffect] = [],
        packages: [CompiledEffectPackage] = [],
        atFrame frame: Int = 0,
        sourceImage: UIImage? = nil,
        sourceIdentity: String = "default"
    ) {
        revisionLock.lock()
        revision += 1
        let currentRevision = revision
        revisionLock.unlock()

        pendingRender?.cancel()
        let original = sourceImage ?? EffectPreviewModel.sample
        let source = max(original.size.width, original.size.height) > 480
            ? (original.preparingThumbnail(of: CGSize(width: 480, height: 480)) ?? original)
            : original
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isCurrent(revision: currentRevision) else { return }
            let packageNodes = packageEffects.compactMap { reference -> PackageEffectNode? in
                guard reference.isEnabled,
                      let package = packages.first(where: {
                          $0.manifest.id == reference.packageID &&
                          $0.manifest.supportsVersion(reference.packageVersion)
                      }) else { return nil }
                let overrides = EffectParameterEvaluator.evaluate(
                    definitions: package.manifest.parameters,
                    baseValues: reference.parameters,
                    keyframes: reference.keyframes ?? [],
                    atFrame: frame
                )
                return PackageEffectNode(
                    package: package,
                    parameterOverrides: overrides,
                    typedParameterOverrides: reference.typedParameters ?? [:]
                )
            }
            let result = self.renderer.render(image: source, effects: effects, packageEffects: packageNodes)
            DispatchQueue.main.async {
                guard self.isCurrent(revision: currentRevision) else { return }
                self.processed = result
                self.processedIdentity = sourceIdentity
            }
        }
        pendingRender = work
        renderQueue.async(execute: work)
    }

    private func isCurrent(revision expected: Int) -> Bool {
        revisionLock.lock()
        defer { revisionLock.unlock() }
        return revision == expected
    }

    deinit {
        pendingRender?.cancel()
    }

    static let sample: UIImage = {
        if let url = Bundle.main.url(
            forResource: "default-preview",
            withExtension: "jpg",
            subdirectory: "AetherEffects/Preview"
        ), let image = UIImage(contentsOfFile: url.path) {
            return image
        }

        let size = CGSize(width: 480, height: 270)
        return UIGraphicsImageRenderer(size: size).image { output in
            let rect = CGRect(origin: .zero, size: size)
            let colors = [UIColor(red: 0.08, green: 0.18, blue: 0.24, alpha: 1).cgColor,
                          UIColor(red: 0.10, green: 0.52, blue: 0.42, alpha: 1).cgColor,
                          UIColor(red: 0.78, green: 0.42, blue: 0.22, alpha: 1).cgColor]
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.52, 1])!
            output.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            output.cgContext.setFillColor(UIColor.white.withAlphaComponent(0.78).cgColor)
            output.cgContext.fillEllipse(in: CGRect(x: 270, y: 24, width: 130, height: 130))
            output.cgContext.setFillColor(UIColor.black.withAlphaComponent(0.22).cgColor)
            output.cgContext.fillEllipse(in: CGRect(x: 52, y: 108, width: 130, height: 130))
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 0, y: 220))
            path.addCurve(to: CGPoint(x: 480, y: 170), controlPoint1: CGPoint(x: 160, y: 40), controlPoint2: CGPoint(x: 320, y: 300))
            output.cgContext.setStrokeColor(UIColor.white.cgColor)
            output.cgContext.setLineWidth(7)
            output.cgContext.addPath(path.cgPath)
            output.cgContext.strokePath()
        }
    }()
}

private struct EffectComparisonPreview: View {
    let effects: [TimelineEffect]
    var packageEffects: [TimelinePackageEffect] = []
    var installedPackages: [CompiledEffectPackage] = []
    var packageRevision = 0
    var currentFrame = 0
    var sourceImage: UIImage? = nil
    var sourceIdentity = "default"
    @StateObject private var model = EffectPreviewModel()

    private var originalImage: UIImage {
        sourceImage ?? EffectPreviewModel.sample
    }

    private var effectedImage: UIImage {
        model.processedIdentity == sourceIdentity ? (model.processed ?? originalImage) : originalImage
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                previewImage(originalImage, size: size)
                    .overlay(alignment: .topLeading) {
                        previewLabel("ORIGINAL")
                    }

                previewImage(effectedImage, size: size)
                    .mask(alignment: .trailing) {
                        Rectangle()
                            .frame(width: size.width / 2, height: size.height)
                    }
                    .overlay(alignment: .topTrailing) {
                        previewLabel("EFFECT")
                    }

                Rectangle()
                    .fill(Color.white.opacity(0.88))
                    .frame(width: 1.5, height: size.height)
                    .offset(x: size.width / 2 - 0.75)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
        }
        .onAppear {
            model.render(effects, packageEffects: packageEffects, packages: installedPackages, atFrame: currentFrame, sourceImage: sourceImage, sourceIdentity: sourceIdentity)
        }
        .onChange(of: effects) {
            model.render($0, packageEffects: packageEffects, packages: installedPackages, atFrame: currentFrame, sourceImage: sourceImage, sourceIdentity: sourceIdentity)
        }
        .onChange(of: packageEffects) {
            model.render(effects, packageEffects: $0, packages: installedPackages, atFrame: currentFrame, sourceImage: sourceImage, sourceIdentity: sourceIdentity)
        }
        .onChange(of: packageRevision) { _ in
            model.render(effects, packageEffects: packageEffects, packages: installedPackages, atFrame: currentFrame, sourceImage: sourceImage, sourceIdentity: sourceIdentity)
        }
        .onChange(of: currentFrame) { _ in
            model.render(effects, packageEffects: packageEffects, packages: installedPackages, atFrame: currentFrame, sourceImage: sourceImage, sourceIdentity: sourceIdentity)
        }
        .onChange(of: sourceIdentity) { _ in
            model.render(effects, packageEffects: packageEffects, packages: installedPackages, atFrame: currentFrame, sourceImage: sourceImage, sourceIdentity: sourceIdentity)
        }
    }

    private func previewImage(_ image: UIImage, size: CGSize) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .clipped()
    }

    private func previewLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 7, weight: .heavy, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(.black.opacity(0.55), in: Capsule())
            .padding(7)
    }
}

private struct InstalledEffectPackageLibraryPanel: View {
    let packages: [CompiledEffectPackage]
    let errorMessage: String?
    let onImport: () -> Void
    let onAdd: (CompiledEffectPackage) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                if let errorMessage {
                    Text(errorMessage).font(.system(size: 11)).foregroundStyle(.red)
                        .padding(.vertical, 8).listRowBackground(AetherTheme.surface)
                }
                if packages.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No installed packages").font(.system(size: 14, weight: .semibold))
                        Text("Install an .aethereffect package to add custom GPU effects here.")
                            .font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    .padding(.vertical, 12)
                    .listRowBackground(AetherTheme.surface)
                }
                ForEach(packages, id: \.manifest.id) { package in
                    HStack(spacing: 12) {
                        if let previewFile = package.manifest.previewFile,
                           let image = UIImage(contentsOfFile: package.packageURL.appendingPathComponent(previewFile).path) {
                            Image(uiImage: image).resizable().scaledToFill().frame(width: 58, height: 58).clipShape(RoundedRectangle(cornerRadius: 9))
                        } else {
                            Image(systemName: "shippingbox.fill").font(.system(size: 22)).foregroundStyle(AetherTheme.accent)
                                .frame(width: 58, height: 58).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 9))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(package.manifest.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                            Text(package.manifest.category.uppercased()).font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                            Text("v\(package.manifest.version)").font(.system(size: 9, design: .monospaced)).foregroundStyle(AetherTheme.subtleText)
                        }
                        Spacer()
                        Button("Add") { onAdd(package); dismiss() }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AetherTheme.background)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(AetherTheme.accent, in: Capsule())
                    }
                    .padding(.vertical, 5)
                    .listRowBackground(AetherTheme.surface)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AetherTheme.background)
            .navigationTitle("Effect Packages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { onImport(); dismiss() } label: {
                        Label("Import", systemImage: "square.and.arrow.down")
                    }.foregroundStyle(AetherTheme.accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(AetherTheme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}


struct VectorDrawingPanel: View {
    let onCommit: ([[Double]]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var strokes: [[CGPoint]] = []
    @State private var currentStroke: [CGPoint] = []
    @State private var showingImporter = false
    @State private var importMessage: String?

    var body: some View {
        NavigationView {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("VECTOR STUDIO").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(1.5).foregroundStyle(AetherTheme.accent)
                        Text("Draw paths directly on the canvas").font(.system(size: 12)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer()
                    Button { strokes.removeAll(); currentStroke.removeAll() } label: {
                        Image(systemName: "trash").foregroundStyle(AetherTheme.secondaryText).frame(width: 38, height: 38)
                            .background(AetherTheme.surface, in: Circle())
                    }
                }
                GeometryReader { geometry in
                    ZStack {
                        RoundedRectangle(cornerRadius: 16).fill(Color(hex: "#101516"))
                        Path { path in
                            stride(from: CGFloat.zero, through: geometry.size.width, by: 24).forEach { x in
                                path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: geometry.size.height))
                            }
                            stride(from: CGFloat.zero, through: geometry.size.height, by: 24).forEach { y in
                                path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                            }
                        }.stroke(.white.opacity(0.045), lineWidth: 0.5)
                        ForEach(strokes.indices, id: \.self) { index in
                            Path { path in
                                guard let first = strokes[index].first else { return }
                                path.move(to: first)
                                for point in strokes[index].dropFirst() { path.addLine(to: point) }
                            }.stroke(AetherTheme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        }
                        Path { path in
                            guard let first = currentStroke.first else { return }
                            path.move(to: first)
                            for point in currentStroke.dropFirst() { path.addLine(to: point) }
                        }.stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16)).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { currentStroke.append($0.location) }
                        .onEnded { _ in if !currentStroke.isEmpty { strokes.append(currentStroke) }; currentStroke.removeAll() })
                }
                .frame(minHeight: 220)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TRACKPAD").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                        Text("Drag to add points").font(.system(size: 9)).foregroundStyle(AetherTheme.subtleText)
                    }
                    Spacer()
                    RoundedRectangle(cornerRadius: 12).fill(AetherTheme.surface).frame(width: 128, height: 68)
                        .overlay(Image(systemName: "hand.draw").font(.system(size: 20)).foregroundStyle(AetherTheme.accent))
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { currentStroke.append(CGPoint(x: $0.location.x / 128 * 320, y: $0.location.y / 68 * 180)) }
                            .onEnded { _ in if !currentStroke.isEmpty { strokes.append(currentStroke) }; currentStroke.removeAll() })
                }
                HStack(spacing: 10) {
                    Button { showingImporter = true } label: {
                        Label("Import SVG", systemImage: "curlybraces").frame(maxWidth: .infinity).padding(12).background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 11))
                    }
                }
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                if let importMessage { Text(importMessage).font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText) }
                Button {
                    let points = strokes.flatMap { $0.map { [Double($0.x / 320), Double($0.y / 180)] } }
                    onCommit(points)
                    dismiss()
                } label: {
                    Text("Create Vector Layer").font(.system(size: 12, weight: .bold)).foregroundStyle(AetherTheme.background)
                        .frame(maxWidth: .infinity).padding(14).background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain).disabled(strokes.flatMap { $0 }.count < 2)
            }
            .padding(16).background(AetherTheme.background)
            .navigationTitle("Vector Drawing").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [UTType(filenameExtension: "svg") ?? .data]) { result in
                switch result {
                case .success(let url): importSVG(url)
                case .failure(let error): importMessage = error.localizedDescription
                }
            }
        }
    }

    private func importSVG(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let xml = String(data: data, encoding: .utf8) else {
            importMessage = "Could not read this SVG file."
            return
        }
        let numbers = xml.replacingOccurrences(of: ",", with: " ").split(whereSeparator: { $0.isWhitespace }).compactMap { Double($0) }
        guard numbers.count >= 4 else {
            importMessage = "This SVG uses path syntax that is not supported by the basic point importer."
            return
        }
        var points: [CGPoint] = []
        for index in stride(from: 0, to: numbers.count - 1, by: 2) {
            points.append(CGPoint(x: CGFloat(numbers[index]), y: CGFloat(numbers[index + 1])))
        }
        strokes.append(points)
        importMessage = "Imported a basic point path. SVG commands, styling and groups are not fully supported."
    }
}
