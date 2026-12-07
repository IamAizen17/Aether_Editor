import SwiftUI

private enum TimelineGraphMode: String, CaseIterable, Identifiable {
    case value
    case speed
    var id: String { rawValue }
    var title: String { self == .value ? "Value" : "Speed" }
}

struct TimelineGraphEditorPanel: View {
    private enum HandleKind {
        case incoming
        case outgoing
    }

    private let onApply: ([TimelineKeyframe]) -> Void
    private let onPreviewChange: ([TimelineKeyframe]) -> Void
    private let onClose: (() -> Void)?
    private let onSeekFrame: ((Int) -> Void)?
    private let currentFrame: Int
    private let initialKeyframes: [TimelineKeyframe]
    @Environment(\.dismiss) private var dismiss
    @State private var keyframes: [TimelineKeyframe]
    @State private var selectedProperty: String
    @State private var selectedDimension = 0
    @State private var graphMode: TimelineGraphMode = .value
    @State private var selectedKeyframeID: UUID?
    @State private var copiedCurve: TimelineKeyframe?
    @State private var copiedKeyframe: TimelineKeyframe?

    init(
        keyframes: [TimelineKeyframe],
        currentFrame: Int = 0,
        onSeekFrame: ((Int) -> Void)? = nil,
        onPreviewChange: @escaping ([TimelineKeyframe]) -> Void = { _ in },
        onClose: (() -> Void)? = nil,
        onApply: @escaping ([TimelineKeyframe]) -> Void
    ) {
        self.onApply = onApply
        self.onPreviewChange = onPreviewChange
        self.onClose = onClose
        self.onSeekFrame = onSeekFrame
        self.currentFrame = max(currentFrame, 0)
        self.initialKeyframes = keyframes.sorted { $0.frame < $1.frame }
        _keyframes = State(initialValue: keyframes.sorted { $0.frame < $1.frame })
        _selectedProperty = State(initialValue: keyframes.first?.property ?? "")
        _selectedKeyframeID = State(initialValue: keyframes.first?.id)
    }

    private var propertyNames: [String] {
        Array(Set(keyframes.map(\.property))).sorted()
    }

    private var propertyKeyframes: [TimelineKeyframe] {
        keyframes.filter { $0.property == selectedProperty }.sorted { $0.frame < $1.frame }
    }

    private var dimensionCount: Int {
        max(propertyKeyframes.map { $0.values.count }.max() ?? 1, 1)
    }

    private var graphTabBinding: Binding<String> {
        Binding(
            get: { graphMode.rawValue },
            set: { graphMode = TimelineGraphMode(rawValue: $0) ?? .value }
        )
    }

    private var panelReadouts: [AetherPropertyPanelReadout] {
        let selected = selectedKeyframe
        let value = selected?.values.indices.contains(selectedDimension) == true
            ? selected?.values[selectedDimension].formatted(.number.precision(.fractionLength(0...2))) ?? "—"
            : "—"
        return [
            AetherPropertyPanelReadout(id: "frame", title: "Frame", value: selected.map { String($0.frame) } ?? "—"),
            AetherPropertyPanelReadout(id: "value", title: "Value", value: value)
        ]
    }

    private var panelActions: [AetherPropertyPanelAction] {
        [
            AetherPropertyPanelAction(id: "previous", title: "Previous", symbol: "chevron.left",
                isEnabled: !propertyKeyframes.isEmpty, action: { selectNeighbor(-1) }),
            AetherPropertyPanelAction(id: "next", title: "Next", symbol: "chevron.right",
                isEnabled: !propertyKeyframes.isEmpty, action: { selectNeighbor(1) }),
            AetherPropertyPanelAction(id: "add", title: "Add Key", symbol: "plus",
                action: addKeyframeAtPlayhead),
            AetherPropertyPanelAction(id: "delete", title: "Delete", symbol: "trash",
                isEnabled: selectedKeyframeID != nil, action: deleteSelectedKeyframe)
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") {
                    onPreviewChange(initialKeyframes)
                    closePanel()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Text("Graph Editor")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AetherTheme.primaryText)
                Spacer()
                Button("Done") {
                    onApply(keyframes)
                    dismiss()
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AetherTheme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Rectangle().fill(AetherTheme.separator).frame(height: 1)

            AetherPropertyPanel(
                title: "Keyframe Graph",
                readouts: panelReadouts,
                tabs: [
                    AetherPropertyPanelTab(id: "value", title: "Value", symbol: "waveform.path"),
                    AetherPropertyPanelTab(id: "speed", title: "Speed", symbol: "speedometer")
                ],
                selectedTab: graphTabBinding,
                actions: panelActions
            ) {
                if propertyNames.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(AetherTheme.accent)
                        Text("No Animation Curves")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AetherTheme.primaryText)
                        Text("Add property keyframes in the timeline or transform controls to edit their curves here.")
                            .font(.system(size: 12))
                            .foregroundStyle(AetherTheme.secondaryText)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 10) {
                        controls
                        graphActions
                        graph
                        if graphMode == .value {
                            HStack(spacing: 12) {
                                legend(color: AetherTheme.accent, title: "Value")
                                legend(color: .orange, title: "Outgoing")
                                legend(color: .cyan, title: "Incoming")
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 9, weight: .medium))
                        } else {
                            Text("Speed is measured in property units per frame.")
                                .font(.system(size: 9))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                        Text("Drag diamonds and easing handles. Changes update the composition preview while dragging.")
                            .font(.system(size: 9))
                            .foregroundStyle(AetherTheme.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                }
            }
        }
        .background(AetherTheme.background.ignoresSafeArea())
        .onChange(of: keyframes, perform: onPreviewChange)
        .onChange(of: selectedProperty) { _ in
            selectedDimension = 0
            selectedKeyframeID = propertyKeyframes.first?.id
        }
        .preferredColorScheme(.dark)
    }

    private func closePanel() {
        if let onClose { onClose() } else { dismiss() }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Picker("Property", selection: $selectedProperty) {
                ForEach(propertyNames, id: \.self) { property in
                    Text(propertyDisplayName(property)).tag(property)
                }
            }
            .pickerStyle(.menu)
            .tint(AetherTheme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)

            if dimensionCount > 1 {
                Picker("Dimension", selection: $selectedDimension) {
                    ForEach(0..<dimensionCount, id: \.self) { index in
                        Text(dimensionName(index)).tag(index)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 140)
            }
        }
        .padding(.horizontal, 16)
    }

    private var graphActions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
            Button { selectNeighbor(-1) } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(propertyKeyframes.isEmpty)
            Button { selectNeighbor(1) } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(propertyKeyframes.isEmpty)
            Button { addKeyframeAtPlayhead() } label: {
                Image(systemName: "plus")
            }
            Button { copiedKeyframe = selectedKeyframe } label: {
                Image(systemName: "doc.on.clipboard")
            }
            .disabled(selectedKeyframe == nil)
            Button { pasteKeyframeAtPlayhead() } label: {
                Image(systemName: "clipboard.badge.plus")
            }
            .disabled(copiedKeyframe == nil)
            Menu {
                ForEach(TimelineEasingPreset.allCases) { preset in
                    Button(preset.title) { applyPreset(preset) }
                }
            } label: {
                Label("Ease", systemImage: "waveform.path")
            }
            .disabled(selectedKeyframeID == nil)
            if selectedProperty == "position" {
                Menu {
                    ForEach(TimelineSpatialBezierMode.allCases) { mode in
                        Button(mode.rawValue.capitalized) { applySpatialMode(mode) }
                    }
                } label: {
                    Label("Spatial", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                }
            }
            Button {
                copiedCurve = selectedKeyframe
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .disabled(selectedKeyframe == nil)
            Button {
                pasteCurve(toAll: false)
            } label: {
                Image(systemName: "clipboard")
            }
            .disabled(copiedCurve == nil || selectedKeyframeID == nil)
            Button {
                pasteCurve(toAll: true)
            } label: {
                Image(systemName: "square.on.square")
            }
            .disabled(copiedCurve == nil || propertyKeyframes.isEmpty)
            if selectedProperty == "position" {
                Button { toggleRoving() } label: {
                    Image(systemName: selectedKeyframe?.isRoving == true ? "point.3.connected.trianglepath.dotted" : "point.3.filled.connected.trianglepath.dotted")
                }
                .disabled(selectedKeyframeID == nil)
            }
            Button(role: .destructive) {
                deleteSelectedKeyframe()
            } label: {
                Image(systemName: "trash")
            }
            .disabled(selectedKeyframeID == nil)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(AetherTheme.primaryText)
            .padding(.horizontal, 16)
        }
    }

    private var selectedKeyframe: TimelineKeyframe? {
        keyframes.first(where: { $0.id == selectedKeyframeID })
    }

    private func selectNeighbor(_ direction: Int) {
        let points = propertyKeyframes
        guard !points.isEmpty else { return }
        let currentIndex = points.firstIndex(where: { $0.id == selectedKeyframeID }) ?? 0
        let nextIndex = min(max(currentIndex + direction, 0), points.count - 1)
        let next = points[nextIndex]
        selectedKeyframeID = next.id
        onSeekFrame?(next.frame)
    }

    private func addKeyframeAtPlayhead() {
        let fallback = propertyKeyframes.first?.values ?? [0]
        let values = TimelineGraphEngine.evaluate(
            keyframes: keyframes,
            property: selectedProperty,
            at: currentFrame,
            fallback: fallback
        )
        keyframes = TimelineGraphEngine.addKeyframe(
            keyframes,
            property: selectedProperty,
            frame: currentFrame,
            values: values,
            interpolation: .easeInOut
        )
        selectedKeyframeID = propertyKeyframes.first(where: { $0.frame == currentFrame })?.id
    }

    private func pasteKeyframeAtPlayhead() {
        guard let copiedKeyframe else { return }
        let pasted = TimelineKeyframe(
            frame: currentFrame,
            property: selectedProperty,
            values: copiedKeyframe.values,
            interpolation: copiedKeyframe.interpolation,
            easeInSpeed: copiedKeyframe.easeInSpeed,
            easeInInfluence: copiedKeyframe.easeInInfluence,
            easeOutSpeed: copiedKeyframe.easeOutSpeed,
            easeOutInfluence: copiedKeyframe.easeOutInfluence,
            isHold: copiedKeyframe.isHold,
            easingPreset: copiedKeyframe.easingPreset,
            isRoving: copiedKeyframe.isRoving == true,
            spatialInTangent: copiedKeyframe.spatialInTangent,
            spatialOutTangent: copiedKeyframe.spatialOutTangent,
            spatialBezierMode: copiedKeyframe.spatialBezierMode
        )
        keyframes.removeAll { $0.property == selectedProperty && $0.frame == currentFrame }
        keyframes.append(pasted)
        keyframes.sort { $0.frame == $1.frame ? $0.property < $1.property : $0.frame < $1.frame }
        selectedKeyframeID = pasted.id
    }

    private func applyPreset(_ preset: TimelineEasingPreset) {
        guard let id = selectedKeyframeID,
              let index = keyframes.firstIndex(where: { $0.id == id }) else { return }
        var updated = keyframes[index]
        updated.easingPreset = preset == .custom || preset == .hold ? nil : preset
        updated.easeInSpeed = []
        updated.easeInInfluence = []
        updated.easeOutSpeed = []
        updated.easeOutInfluence = []
        updated.isHold = preset == .hold
        updated.legacyInterpolation = preset == .hold ? .hold : nil
        keyframes[index] = updated
    }

    private func pasteCurve(toAll: Bool) {
        guard let copiedCurve else { return }
        let targets = toAll
            ? propertyKeyframes.map(\.id)
            : selectedKeyframeID.map { [$0] } ?? []
        for id in targets {
            guard let index = keyframes.firstIndex(where: { $0.id == id }) else { continue }
            keyframes[index].easingPreset = copiedCurve.easingPreset
            keyframes[index].easeInSpeed = copiedCurve.easeInSpeed
            keyframes[index].easeInInfluence = copiedCurve.easeInInfluence
            keyframes[index].easeOutSpeed = copiedCurve.easeOutSpeed
            keyframes[index].easeOutInfluence = copiedCurve.easeOutInfluence
            keyframes[index].isHold = copiedCurve.isHold
            keyframes[index].legacyInterpolation = copiedCurve.legacyInterpolation
        }
    }

    private func applySpatialMode(_ mode: TimelineSpatialBezierMode) {
        keyframes = TimelineGraphEngine.applySpatialBezierMode(mode, to: keyframes, property: selectedProperty)
    }

    private func toggleRoving() {
        guard let id = selectedKeyframeID,
              let index = keyframes.firstIndex(where: { $0.id == id }) else { return }
        keyframes[index].isRoving = keyframes[index].isRoving == true ? nil : true
        keyframes = TimelineGraphEngine.reflowRovingKeyframes(keyframes, property: selectedProperty)
    }

    private func deleteSelectedKeyframe() {
        guard let id = selectedKeyframeID else { return }
        keyframes.removeAll { $0.id == id }
        selectedKeyframeID = propertyKeyframes.first?.id
    }

    private var graph: some View {
        GeometryReader { geometry in
            let rect = CGRect(x: 38, y: 12, width: max(geometry.size.width - 52, 1), height: max(geometry.size.height - 38, 1))
            let range = graphValueRange
            let frames = frameRange
            ZStack(alignment: .topLeading) {
                graphGrid(in: rect)
                if graphMode == .value {
                    ForEach(0..<max(propertyKeyframes.count - 1, 0), id: \.self) { index in
                        let start = propertyKeyframes[index]
                        let end = propertyKeyframes[index + 1]
                        let segment = TimelineGraphEngine.bezierSegment(from: start, to: end, dimension: selectedDimension, includeSpatialTangents: false)
                        let p0 = point(time: segment.start.time, value: segment.start.value, in: rect, frames: frames, values: range)
                        let p1 = point(time: segment.control1.time, value: segment.control1.value, in: rect, frames: frames, values: range)
                        let p2 = point(time: segment.control2.time, value: segment.control2.value, in: rect, frames: frames, values: range)
                        let p3 = point(time: segment.end.time, value: segment.end.value, in: rect, frames: frames, values: range)
    
                        let curvePoints = curveSamples(from: start, to: end, rect: rect, frames: frames, values: range)
                        Path { path in
                            path.move(to: p0)
                            for (pointIndex, location) in curvePoints.enumerated() where pointIndex > 0 {
                                path.addLine(to: location)
                            }
                        }
                        .stroke(AetherTheme.accent, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
    
                        if start.easingPreset == nil || start.easingPreset == .custom {
                            Path { path in
                                path.move(to: p0)
                                path.addLine(to: p1)
                                path.move(to: p3)
                                path.addLine(to: p2)
                            }
                            .stroke(AetherTheme.separator, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

                            handle(at: p1, color: .orange) { location in
                                updateHandle(segmentIndex: index, kind: .outgoing, location: location, rect: rect, frames: frames, values: range)
                            }
                            handle(at: p2, color: .cyan) { location in
                                updateHandle(segmentIndex: index, kind: .incoming, location: location, rect: rect, frames: frames, values: range)
                            }
                        }
                    }
    
    
                } else {
                    let samples = speedSamples
                    Path { path in
                        for (index, sample) in samples.enumerated() {
                            let location = point(time: sample.frame, value: sample.speed, in: rect, frames: frames, values: range)
                            if index == 0 { path.move(to: location) } else { path.addLine(to: location) }
                        }
                    }
                    .stroke(.cyan, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                }

                ForEach(propertyKeyframes) { keyframe in
                    let value = graphMode == .value
                        ? (keyframe.values.indices.contains(selectedDimension) ? keyframe.values[selectedDimension] : 0)
                        : speedAtFrame(keyframe.frame)
                    let position = point(time: Double(keyframe.frame), value: value, in: rect, frames: frames, values: range)
                    Circle()
                        .fill(AetherTheme.accent)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(AetherTheme.background, lineWidth: 2))
                        .position(position)
                        .contentShape(Rectangle().inset(by: -14))
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .named("timelineGraph"))
                                .onChanged { gesture in
                                    updateKeyframe(id: keyframe.id, location: gesture.location, rect: rect, frames: frames, values: range)
                                }
                        )
                        .accessibilityLabel("Keyframe at frame \(keyframe.frame)")
                        .overlay(Circle().stroke(selectedKeyframeID == keyframe.id ? Color.white : Color.clear, lineWidth: 2))
                        .simultaneousGesture(TapGesture().onEnded { selectedKeyframeID = keyframe.id })
                }

                Text(graphMode == .value ? "VALUE" : "SPEED")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
                    .rotationEffect(.degrees(-90))
                    .position(x: 10, y: rect.midY)
                Text("FRAME")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
                    .position(x: rect.midX, y: geometry.size.height - 7)
            }
            .coordinateSpace(name: "timelineGraph")
        }
        .frame(height: 300)
        .padding(.horizontal, 10)
        .background(AetherTheme.elevated, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 12)
    }

    private func graphGrid(in rect: CGRect) -> some View {
        Canvas { context, _ in
            for step in 0...4 {
                let y = rect.minY + rect.height * CGFloat(step) / 4
                var line = Path()
                line.move(to: CGPoint(x: rect.minX, y: y))
                line.addLine(to: CGPoint(x: rect.maxX, y: y))
                context.stroke(line, with: .color(AetherTheme.separator.opacity(0.7)), lineWidth: 0.7)
                let value = graphValueRange.upperBound - (graphValueRange.upperBound - graphValueRange.lowerBound) * Double(step) / 4
                context.draw(
                    Text(String(format: "%.2f", value)).font(.system(size: 8, design: .monospaced)).foregroundColor(AetherTheme.secondaryText),
                    at: CGPoint(x: 18, y: y)
                )
            }
            for step in 0...4 {
                let x = rect.minX + rect.width * CGFloat(step) / 4
                var line = Path()
                line.move(to: CGPoint(x: x, y: rect.minY))
                line.addLine(to: CGPoint(x: x, y: rect.maxY))
                context.stroke(line, with: .color(AetherTheme.separator.opacity(0.45)), lineWidth: 0.7)
            }
        }
    }

    private func handle(at point: CGPoint, color: Color, onDrag: @escaping (CGPoint) -> Void) -> some View {
        Circle()
            .fill(color)
            .frame(width: 12, height: 12)
            .overlay(Circle().stroke(AetherTheme.background, lineWidth: 1.5))
            .position(point)
            .contentShape(Rectangle().inset(by: -12))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("timelineGraph"))
                    .onChanged { onDrag($0.location) }
            )
    }

    private func updateKeyframe(id: UUID, location: CGPoint, rect: CGRect, frames: ClosedRange<Double>, values: ClosedRange<Double>) {
        guard let index = keyframes.firstIndex(where: { $0.id == id }) else { return }
        let mapped = coordinates(for: location, in: rect, frames: frames, values: values)
        var keyframe = keyframes[index]
        keyframe.frame = max(Int(mapped.time.rounded()), 0)
        if graphMode == .value {
            if keyframe.values.count <= selectedDimension {
                keyframe.values.append(contentsOf: repeatElement(0, count: selectedDimension + 1 - keyframe.values.count))
            }
            keyframe.values[selectedDimension] = mapped.value
        }
        keyframes[index] = keyframe
        keyframes.sort { $0.frame == $1.frame ? $0.property < $1.property : $0.frame < $1.frame }
    }

    private func updateHandle(segmentIndex: Int, kind: HandleKind, location: CGPoint, rect: CGRect, frames: ClosedRange<Double>, values: ClosedRange<Double>) {
        let points = propertyKeyframes
        guard points.indices.contains(segmentIndex), points.indices.contains(segmentIndex + 1) else { return }
        let start = points[segmentIndex]
        let end = points[segmentIndex + 1]
        let mapped = coordinates(for: location, in: rect, frames: frames, values: values)
        let span = Double(max(end.frame - start.frame, 1))
        switch kind {
        case .outgoing:
            guard let index = keyframes.firstIndex(where: { $0.id == start.id }) else { return }
            let dt = min(max(mapped.time - Double(start.frame), span * 0.001), span)
            var updated = keyframes[index]
            let base = start.values.indices.contains(selectedDimension) ? start.values[selectedDimension] : 0
            updated.setEase(dimension: selectedDimension, outgoingSpeed: (mapped.value - base) / dt, outgoingInfluence: dt / span)
            keyframes[index] = updated
        case .incoming:
            guard let index = keyframes.firstIndex(where: { $0.id == end.id }) else { return }
            let dt = min(max(Double(end.frame) - mapped.time, span * 0.001), span)
            var updated = keyframes[index]
            let base = end.values.indices.contains(selectedDimension) ? end.values[selectedDimension] : 0
            updated.setEase(dimension: selectedDimension, incomingSpeed: (base - mapped.value) / dt, incomingInfluence: dt / span)
            keyframes[index] = updated
        }
    }

    private func curveSamples(
        from start: TimelineKeyframe,
        to end: TimelineKeyframe,
        rect: CGRect,
        frames: ClosedRange<Double>,
        values: ClosedRange<Double>
    ) -> [CGPoint] {
        let span = max(end.frame - start.frame, 1)
        return (0...32).map { sampleIndex in
            let frame = start.frame + Int((Double(span) * Double(sampleIndex) / 32).rounded())
            let evaluated = TimelineGraphEngine.evaluate(
                keyframes: keyframes,
                property: selectedProperty,
                at: frame,
                fallback: start.values
            )
            let value = evaluated.indices.contains(selectedDimension) ? evaluated[selectedDimension] : 0
            return point(time: Double(frame), value: value, in: rect, frames: frames, values: values)
        }
    }

    private func point(time: Double, value: Double, in rect: CGRect, frames: ClosedRange<Double>, values: ClosedRange<Double>) -> CGPoint {
        let frameSpan = max(frames.upperBound - frames.lowerBound, 1)
        let valueSpan = max(values.upperBound - values.lowerBound, 0.0001)
        return CGPoint(
            x: rect.minX + CGFloat((time - frames.lowerBound) / frameSpan) * rect.width,
            y: rect.maxY - CGFloat((value - values.lowerBound) / valueSpan) * rect.height
        )
    }

    private func coordinates(for point: CGPoint, in rect: CGRect, frames: ClosedRange<Double>, values: ClosedRange<Double>) -> (time: Double, value: Double) {
        let x = min(max((point.x - rect.minX) / max(rect.width, 1), 0), 1)
        let y = min(max((rect.maxY - point.y) / max(rect.height, 1), 0), 1)
        return (
            frames.lowerBound + Double(x) * (frames.upperBound - frames.lowerBound),
            values.lowerBound + Double(y) * (values.upperBound - values.lowerBound)
        )
    }

    private var frameRange: ClosedRange<Double> {
        let frames = propertyKeyframes.map { Double($0.frame) }
        let lower = max((frames.min() ?? 0) - 1, 0)
        let upper = max((frames.max() ?? 1) + 1, lower + 1)
        return lower...upper
    }

    private var speedSamples: [(frame: Double, speed: Double)] {
        guard let first = propertyKeyframes.first, let last = propertyKeyframes.last,
              last.frame > first.frame else { return [] }
        let step = max((last.frame - first.frame) / 120, 1)
        var result: [(frame: Double, speed: Double)] = []
        var frame = first.frame
        while frame <= last.frame {
            result.append((Double(frame), speedAtFrame(frame)))
            frame += step
        }
        if result.last?.frame != Double(last.frame) {
            result.append((Double(last.frame), speedAtFrame(last.frame)))
        }
        return result
    }

    private func speedAtFrame(_ frame: Int) -> Double {
        guard let first = propertyKeyframes.first, let last = propertyKeyframes.last else { return 0 }
        let lower = max(frame - 1, first.frame)
        let upper = min(frame + 1, last.frame)
        guard upper > lower else { return 0 }
        let before = TimelineGraphEngine.evaluate(
            keyframes: keyframes, property: selectedProperty, at: lower, fallback: []
        )
        let after = TimelineGraphEngine.evaluate(
            keyframes: keyframes, property: selectedProperty, at: upper, fallback: []
        )
        guard before.indices.contains(selectedDimension), after.indices.contains(selectedDimension) else { return 0 }
        return (after[selectedDimension] - before[selectedDimension]) / Double(upper - lower)
    }

    private var speedRange: ClosedRange<Double> {
        let values = speedSamples.map(\.speed)
        let minimum = values.min() ?? -1
        let maximum = values.max() ?? 1
        let padding = max((maximum - minimum) * 0.15, 0.1)
        return (minimum - padding)...(maximum + padding)
    }

    private var graphValueRange: ClosedRange<Double> {
        graphMode == .value ? valueRange : speedRange
    }

    private var valueRange: ClosedRange<Double> {
        let values = propertyKeyframes.compactMap { $0.values.indices.contains(selectedDimension) ? $0.values[selectedDimension] : nil }
        let minimum = values.min() ?? 0
        let maximum = values.max() ?? 1
        let padding = max((maximum - minimum) * 0.15, 1)
        return (minimum - padding)...(maximum + padding)
    }

    private func propertyDisplayName(_ property: String) -> String {
        property.split(separator: ":").last.map(String.init)?.replacingOccurrences(of: "_", with: " ").capitalized ?? property.capitalized
    }

    private func dimensionName(_ index: Int) -> String {
        ["X", "Y", "Z", "W"][min(index, 3)]
    }

    private func legend(color: Color, title: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).foregroundStyle(AetherTheme.secondaryText)
        }
    }
}
