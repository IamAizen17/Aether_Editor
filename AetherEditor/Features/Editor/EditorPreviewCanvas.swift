import AVKit
import SwiftUI
import UIKit

struct EditorPreviewCanvas: View {
    let project: EditorProject
    let selectedAsset: MediaAsset?
    let mediaURL: URL?
    let player: AVPlayer?
    var showGrid: Bool = false
    var showCameraFrame: Bool = false
    @Binding var scaleMode: String
    var scaleLocked: Bool = false
    @State private var gestureScale: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            let aspect = CGFloat(project.width) / CGFloat(max(project.height, 1))
            ZStack {
                RoundedRectangle(cornerRadius: 9)
                    .fill(Color(hex: project.backgroundHex))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.12), lineWidth: 1)
                    }
                if let asset = selectedAsset, let mediaURL {
                    mediaContent(for: asset, at: mediaURL)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    emptyPreview
                }
            }
            .frame(
                width: min(proxy.size.width, proxy.size.height * aspect) * scaleFactor,
                height: min(proxy.size.height, proxy.size.width / max(aspect, 0.01)) * scaleFactor
            )
            .gesture(MagnificationGesture().onEnded { value in
                guard !scaleLocked else { return }
                gestureScale = min(max(gestureScale * value, 0.25), 2.0)
            })
            .onTapGesture(count: 2) {
                if !scaleLocked {
                    gestureScale = 1
                    scaleMode = "Fit"
                }
            }
            .overlay {
                if showGrid { CompositionGridOverlay() }
                if showCameraFrame {
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(AetherTheme.accent.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .padding(10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
    }

    private var scaleFactor: CGFloat {
        let preset: CGFloat
        switch scaleMode {
        case "25%": preset = 0.25
        case "50%": preset = 0.5
        case "75%": preset = 0.75
        case "100%": preset = 1
        case "200%": preset = 2
        default: preset = 1
        }
        return min(max(preset * gestureScale, 0.25), 2.0)
    }

    @ViewBuilder
    private func mediaContent(for asset: MediaAsset, at url: URL) -> some View {
        switch asset.kind {
        case .video:
            if let player {
                PlayerSurface(player: player).accessibilityLabel("Video preview: \(asset.originalName)")
            } else { mediaUnavailable }
        case .image:
            if let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: project.backgroundHex))
                    .accessibilityLabel("Image preview: \(asset.originalName)")
            } else { mediaUnavailable }
        case .audio:
            VStack(spacing: 14) {
                Image(systemName: "waveform").font(.system(size: 44, weight: .ultraLight)).foregroundStyle(AetherTheme.accent)
                Text(asset.originalName).font(.system(size: 12, weight: .medium)).foregroundStyle(AetherTheme.primaryText).lineLimit(2).multilineTextAlignment(.center)
                Text("AUDIO PREVIEW").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1.8).foregroundStyle(AetherTheme.secondaryText)
            }
            .padding(24)
        case .unknown:
            VStack(spacing: 10) {
                Image(systemName: "doc").font(.system(size: 34, weight: .ultraLight)).foregroundStyle(AetherTheme.secondaryText)
                Text(asset.originalName).font(.system(size: 11)).foregroundStyle(AetherTheme.primaryText).lineLimit(2).multilineTextAlignment(.center)
            }
            .padding(24)
        }
    }

    private var emptyPreview: some View {
        VStack(spacing: 10) {
            Image(systemName: "play.rectangle").font(.system(size: 34, weight: .ultraLight)).foregroundStyle(AetherTheme.primaryText.opacity(0.22))
            Text("PREVIEW").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(2).foregroundStyle(AetherTheme.primaryText.opacity(0.35))
            Text("Import media to see it here").font(.system(size: 10)).foregroundStyle(AetherTheme.primaryText.opacity(0.25))
        }
    }

    private var mediaUnavailable: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 25)).foregroundStyle(AetherTheme.secondaryText)
            Text("Preview unavailable").font(.system(size: 11)).foregroundStyle(AetherTheme.secondaryText)
        }
    }
}

private struct PlayerSurface: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = false
        controller.videoGravity = .resizeAspect
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }
}

private struct CompositionGridOverlay: View {
    var body: some View {
        GeometryReader { geometry in
            Path { path in
                for index in 1...2 {
                    let x = geometry.size.width * CGFloat(index) / 3
                    let y = geometry.size.height * CGFloat(index) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: geometry.size.height))
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 0.6, dash: [4, 4]))
        }
        .allowsHitTesting(false)
    }
}
