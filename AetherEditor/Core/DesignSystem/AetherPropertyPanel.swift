import SwiftUI

struct AetherPropertyPanelTab: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
}

struct AetherPropertyPanelReadout: Identifiable {
    let id: String
    let title: String
    let value: String
}

struct AetherPropertyPanelAction: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var isActive = false
    var isEnabled = true
    let action: () -> Void
}

struct AetherPropertyPanel<Content: View>: View {
    let title: String
    let readouts: [AetherPropertyPanelReadout]
    let tabs: [AetherPropertyPanelTab]
    @Binding var selectedTab: String
    let actions: [AetherPropertyPanelAction]
    let content: Content

    init(
        title: String,
        readouts: [AetherPropertyPanelReadout],
        tabs: [AetherPropertyPanelTab],
        selectedTab: Binding<String>,
        actions: [AetherPropertyPanelAction],
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.readouts = readouts
        self.tabs = tabs
        self._selectedTab = selectedTab
        self.actions = actions
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(AetherTheme.separator).frame(height: 1)
            if !tabs.isEmpty {
                tabBar
                Rectangle().fill(AetherTheme.separator).frame(height: 1)
            }
            HStack(spacing: 0) {
                if !actions.isEmpty {
                    utilityRail
                    Rectangle().fill(AetherTheme.separator).frame(width: 1)
                }
                centerSurface
            }
        }
        .background(AetherTheme.background)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(AetherTheme.secondaryText)
            Spacer(minLength: 4)
            ForEach(readouts) { readout in
                readoutView(readout)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func readoutView(_ readout: AetherPropertyPanelReadout) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(readout.title.uppercased())
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(AetherTheme.subtleText)
            Text(readout.value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(AetherTheme.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private var utilityRail: some View {
        VStack(spacing: 13) {
            ForEach(actions) { action in
                utilityButton(action)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
        .padding(.top, 12)
        .frame(width: 56)
        .background(AetherTheme.surface)
    }

    private func utilityButton(_ action: AetherPropertyPanelAction) -> some View {
        Button(action: action.action) {
            VStack(spacing: 4) {
                Image(systemName: action.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(height: 19)
                Text(action.title)
                    .font(.system(size: 7, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(action.isActive ? AetherTheme.accent : AetherTheme.secondaryText)
            .frame(width: 46, height: 39)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!action.isEnabled)
        .opacity(action.isEnabled ? 1 : 0.35)
    }

    private var centerSurface: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(tabs) { tab in
                    Button {
                        selectedTab = tab.id
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 11, weight: .semibold))
                            Text(tab.title)
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(selectedTab == tab.id ? AetherTheme.accent : AetherTheme.secondaryText)
                        .padding(.horizontal, 11)
                        .frame(height: 32)
                        .background(
                            selectedTab == tab.id ? AetherTheme.accent.opacity(0.12) : AetherTheme.elevated,
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(selectedTab == tab.id ? AetherTheme.accent.opacity(0.55) : AetherTheme.separator, lineWidth: 0.7)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(AetherTheme.surface)
    }


}

struct AetherTrackpad: View {
    @Binding var x: Double
    @Binding var y: Double
    let xRange: ClosedRange<Double>
    let yRange: ClosedRange<Double>
    var onEditingChanged: ((Bool) -> Void)? = nil

    @State private var fineMode = false
    @State private var isDragging = false
    @State private var dragStartX = 0.0
    @State private var dragStartY = 0.0

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let normalizedX = min(max((x - xRange.lowerBound) / max(xRange.upperBound - xRange.lowerBound, 0.0001), 0), 1)
            let normalizedY = min(max((y - yRange.lowerBound) / max(yRange.upperBound - yRange.lowerBound, 0.0001), 0), 1)
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 7)
                    .fill(AetherTheme.surface)
                    .overlay {
                        Canvas { context, canvasSize in
                            var grid = Path()
                            for index in 1..<4 {
                                let x = canvasSize.width * CGFloat(index) / 4
                                let y = canvasSize.height * CGFloat(index) / 4
                                grid.move(to: CGPoint(x: x, y: 0))
                                grid.addLine(to: CGPoint(x: x, y: canvasSize.height))
                                grid.move(to: CGPoint(x: 0, y: y))
                                grid.addLine(to: CGPoint(x: canvasSize.width, y: y))
                            }
                            context.stroke(grid, with: .color(AetherTheme.separator), lineWidth: 1)
                            var axes = Path()
                            axes.move(to: CGPoint(x: canvasSize.width / 2, y: 0))
                            axes.addLine(to: CGPoint(x: canvasSize.width / 2, y: canvasSize.height))
                            axes.move(to: CGPoint(x: 0, y: canvasSize.height / 2))
                            axes.addLine(to: CGPoint(x: canvasSize.width, y: canvasSize.height / 2))
                            context.stroke(axes, with: .color(AetherTheme.secondaryText.opacity(0.55)), lineWidth: 1)
                        }
                    }
                    .overlay {
                        Text("Slide here to move the layer")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(AetherTheme.secondaryText.opacity(0.8))
                            .allowsHitTesting(false)
                    }
                    .overlay {
                        Circle()
                            .fill(AetherTheme.accent)
                            .frame(width: 13, height: 13)
                            .overlay(Circle().stroke(AetherTheme.background, lineWidth: 2))
                            .position(x: normalizedX * size.width, y: (1 - normalizedY) * size.height)
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                if !isDragging {
                                    isDragging = true
                                    dragStartX = x
                                    dragStartY = y
                                    onEditingChanged?(true)
                                }
                                let sensitivity = fineMode ? 0.2 : 1.0
                                let xDelta = Double(gesture.translation.width / max(size.width, 1)) * (xRange.upperBound - xRange.lowerBound) * sensitivity
                                let yDelta = Double(gesture.translation.height / max(size.height, 1)) * (yRange.upperBound - yRange.lowerBound) * sensitivity
                                x = min(max(dragStartX + xDelta, xRange.lowerBound), xRange.upperBound)
                                y = min(max(dragStartY - yDelta, yRange.lowerBound), yRange.upperBound)
                            }
                            .onEnded { _ in
                                isDragging = false
                                onEditingChanged?(false)
                            }
                    )

                Button {
                    fineMode.toggle()
                } label: {
                    Text(fineMode ? "FINE ON" : "FINE")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(fineMode ? AetherTheme.background : AetherTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(fineMode ? AetherTheme.accent : AetherTheme.elevated, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(8)
            }
        }
        .frame(minHeight: 145)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Position trackpad")
    }
}

struct AetherPairedRulerSlider: View {
    let title: String
    let firstTitle: String
    let secondTitle: String
    @Binding var firstValue: Double
    @Binding var secondValue: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var suffix: String = ""
    @Binding var isLinked: Bool
    var onEditingChanged: ((Bool) -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.secondaryText)
                Spacer()
                Button {
                    isLinked.toggle()
                    if isLinked { secondValue = firstValue }
                } label: {
                    Label(isLinked ? "Linked" : "Unlinked", systemImage: isLinked ? "link" : "link.slash")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isLinked ? AetherTheme.accent : AetherTheme.secondaryText)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 12) {
                AetherRulerSlider(title: firstTitle, value: Binding(
                    get: { firstValue },
                    set: { firstValue = $0; if isLinked { secondValue = $0 } }
                ), range: range, step: step, suffix: suffix, onEditingChanged: onEditingChanged)
                AetherRulerSlider(title: secondTitle, value: Binding(
                    get: { secondValue },
                    set: { secondValue = $0; if isLinked { firstValue = $0 } }
                ), range: range, step: step, suffix: suffix, onEditingChanged: onEditingChanged)
            }
        }
    }
}
