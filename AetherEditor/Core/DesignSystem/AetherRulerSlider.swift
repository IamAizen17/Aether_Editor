import SwiftUI

struct AetherRulerSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var suffix: String = ""
    var tickCount: Int = 21

    private var progress: CGFloat {
        CGFloat((value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(AetherTheme.primaryText)
                Spacer()
                Text("\(formattedValue)\(suffix)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(AetherTheme.accent)
            }
            GeometryReader { geometry in
                let width = max(geometry.size.width, 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(AetherTheme.elevated).frame(height: 5).offset(y: 8)
                    Capsule().fill(AetherTheme.accent.opacity(0.8)).frame(width: width * progress, height: 5).offset(y: 8)
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(0..<max(tickCount, 2), id: \.self) { index in
                            Rectangle()
                                .fill(index.isMultiple(of: 5) ? AetherTheme.secondaryText : AetherTheme.subtleText)
                                .frame(width: 1, height: index.isMultiple(of: 5) ? 13 : 7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .frame(height: 16)
                    Circle().fill(AetherTheme.primaryText)
                        .frame(width: 17, height: 17)
                        .overlay(Circle().stroke(AetherTheme.accent, lineWidth: 3))
                        .shadow(color: AetherTheme.accent.opacity(0.35), radius: 5)
                        .offset(x: min(max(width * progress - 8.5, 0), width - 17), y: 2)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                    let fraction = min(max(gesture.location.x / width, 0), 1)
                    let raw = range.lowerBound + Double(fraction) * (range.upperBound - range.lowerBound)
                    let snapped = (raw / max(step, 0.0001)).rounded() * step
                    value = min(max(snapped, range.lowerBound), range.upperBound)
                })
            }
            .frame(height: 20)
            HStack {
                Text("\(range.lowerBound.formatted())\(suffix)")
                Spacer()
                Text("\(range.upperBound.formatted())\(suffix)")
            }
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(AetherTheme.subtleText)
        }
        .padding(.vertical, 2)
    }

    private var formattedValue: String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)
    }
}
