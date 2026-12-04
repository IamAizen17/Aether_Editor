import SwiftUI

struct EditorPreviewCanvas: View {
    let project: EditorProject

    var body: some View {
        GeometryReader { proxy in
            let aspect = CGFloat(project.width) / CGFloat(max(project.height, 1))
            ZStack {
                RoundedRectangle(cornerRadius: 9)
                    .fill(Color.black)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    }
                VStack(spacing: 10) {
                    Image(systemName: "play.rectangle")
                        .font(.system(size: 34, weight: .ultraLight))
                        .foregroundStyle(.white.opacity(0.22))
                    Text("PREVIEW")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.35))
                    Text("Your composition appears here")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.25))
                }
            }
            .frame(width: min(proxy.size.width, proxy.size.height * aspect),
                   height: min(proxy.size.height, proxy.size.width / max(aspect, 0.01)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Composition preview, \(project.width) by \(project.height)")
    }
}
