import SwiftUI
import UniformTypeIdentifiers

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
        ("Adjustment Layer", "slider.horizontal.3", .adjustment),
        ("Empty Group", "folder.badge.plus", .group),
        ("Project", "square.stack.3d.up", nil),
        ("Auto Caption", "captions.bubble", nil),
        ("Camera", "camera", .camera)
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
                            else if item.0 == "Auto Caption" { }
                            else if let source = item.2 { onAdd(source, item.0); dismiss() }
                        } label: {
                            VStack(spacing: 9) {
                                Image(systemName: item.1).font(.system(size: 21, weight: .medium))
                                    .foregroundStyle(item.0 == "Auto Caption" ? AetherTheme.subtleText : AetherTheme.accent)
                                Text(item.0).font(.system(size: 10, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                                    .multilineTextAlignment(.center).lineLimit(2).frame(height: 28)
                                if item.0 == "Auto Caption" {
                                    Text("WHISPER").font(.system(size: 7, weight: .bold, design: .monospaced)).foregroundStyle(AetherTheme.subtleText)
                                }
                            }
                            .frame(maxWidth: .infinity).frame(height: 106)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AetherTheme.separator, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(item.0 == "Auto Caption")
                    }
                }
                Text("Nulls are non-rendering control layers. Adjustment layers are prepared for effects on lower tracks. Empty groups organize related layers.")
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
    let onChange: ([TimelineEffect]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var radialBlurEnabled = false
    @State private var radius = 18.0

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("EFFECTS").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(1.5).foregroundStyle(AetherTheme.accent)
                        Text("Layer effect stack").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(AetherTheme.primaryText)
                    }
                    Spacer()
                    Text("METAL").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(AetherTheme.accent)
                        .padding(8).background(AetherTheme.accent.opacity(0.1), in: Capsule())
                }
                HStack(spacing: 12) {
                    Image(systemName: "camera.filters").font(.system(size: 22)).foregroundStyle(AetherTheme.accent)
                        .frame(width: 42, height: 42).background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Radial Blur").font(.system(size: 13, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                        Text("GPU-accelerated effect").font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                    }
                    Spacer()
                    Toggle("Radial Blur", isOn: $radialBlurEnabled).labelsHidden().tint(AetherTheme.accent)
                }
                .padding(12).background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("BLUR RADIUS").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(AetherTheme.secondaryText)
                        Spacer()
                        Text("\(Int(radius))").font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(AetherTheme.accent)
                    }
                    Slider(value: $radius, in: 0...100, step: 1).tint(AetherTheme.accent).disabled(!radialBlurEnabled)
                }
                .padding(13).background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                Text("Effect parameters are saved in the layer stack. Composition pre-rendering applies the same effect settings.")
                    .font(.system(size: 10)).foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Button {
                    var updated = effects.filter { $0.kind != .radialBlur }
                    if radialBlurEnabled { updated.append(TimelineEffect(kind: .radialBlur, parameters: ["radius": radius])) }
                    onChange(updated)
                    dismiss()
                } label: {
                    Text("Apply Effects").font(.system(size: 12, weight: .bold)).foregroundStyle(AetherTheme.background)
                        .frame(maxWidth: .infinity).padding(14).background(AetherTheme.accent, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            .padding(18).background(AetherTheme.background)
            .navigationTitle("Effects").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear {
                if let effect = effects.first(where: { $0.kind == .radialBlur }) {
                    radialBlurEnabled = effect.isEnabled
                    radius = effect.parameters["radius"] ?? 18
                }
            }
        }
    }
}

struct VectorDrawingPanel: View {
    let onCommit: ([[Double]]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var strokes: [[CGPoint]] = []
    @State private var currentStroke: [CGPoint] = []
    @State private var showingImporter = false
    @State private var importingPSD = false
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
                    Button { importingPSD = false; showingImporter = true } label: {
                        Label("Import SVG", systemImage: "curlybraces").frame(maxWidth: .infinity).padding(12).background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 11))
                    }
                    Button { importingPSD = true; showingImporter = true } label: {
                        Label("Import Layered PSD", systemImage: "square.stack.3d.up").frame(maxWidth: .infinity).padding(12).background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 11))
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
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [importingPSD ? (UTType(filenameExtension: "psd") ?? .data) : (UTType(filenameExtension: "svg") ?? .data)]) { result in
                switch result {
                case .success(let url):
                    if importingPSD {
                        importMessage = "Layered PSD parsing is not available yet. The PSD is selected, but its layers are not imported."
                    } else {
                        importSVG(url)
                    }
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
