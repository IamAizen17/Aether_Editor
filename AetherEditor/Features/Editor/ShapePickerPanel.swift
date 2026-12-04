import SwiftUI

struct ShapePickerPanel: View {
    let onSelect: (TimelineShapeKind) -> Void
    @Environment(\.dismiss) private var dismiss
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 9), count: 4)

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(TimelineShapeKind.allCases) { kind in
                        Button {
                            onSelect(kind)
                            dismiss()
                        } label: {
                            VStack(spacing: 9) {
                                Image(systemName: kind.symbol)
                                    .font(.system(size: 23, weight: .medium))
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(AetherTheme.accent)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                Text(kind.title)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(AetherTheme.primaryText)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .frame(height: 24)
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 11)
                            .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(AetherTheme.separator, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add \(kind.title) shape layer")
                    }
                }
                .padding(16)
            }
            .background(AetherTheme.background)
            .navigationTitle("Shape Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
