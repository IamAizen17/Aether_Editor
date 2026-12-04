# Aether Editor

Aether Editor is a native iOS and iPadOS video and motion-graphics editor. Its interaction direction draws from Alight Motion's mobile workflow and desktop compositing tools such as After Effects, while maintaining an original Aether interface and implementation.

## Project status

**Early implementation.** The repository now contains a native SwiftUI application target and an initial project/media foundation. The app has not yet been built or run on an Apple development environment. Preview rendering, timeline editing, effects, animation, and export are not implemented yet.

## Platform

- iOS 16.0+
- iPadOS 16.0+
- Universal iPhone and iPad target
- Newer OS capabilities must be optional enhancements with iOS 16-compatible fallbacks.

The device floor is iPhone X and newer, subject to each device's supported OS version. iPad layouts are required and must adapt to orientation and available space.

## Implemented foundation

- SwiftUI app entry point and project library.
- Project creation and versioned Codable project model.
- JSON project persistence in the app's Application Support directory.
- Project-owned media storage.
- Document-picker import for supported video, image, and audio files.
- Initial editor workspace shell with preview placeholder, media list, playback controls, and contextual dock.

These are initial foundations, not a completed editing pipeline. Import metadata extraction, thumbnails, preview decoding, timeline clips, autosave/recovery, and media relinking remain future work.

## Product direction

- Bottom contextual editing dock.
- Layer selection with contextual bottom sheet.
- Compact and dedicated transform workspaces.
- Continuous position trackpad and precision ruler controls.
- Expandable timeline and graph editor.
- Effect browser, effect stack, and effect inspector.
- Versioned project format and robust media asset management.
- Independently implemented composition rendering and export.

See [Design.md](Design.md) and [docs/design.md](docs/design.md) for the approved interaction direction.

## Architecture and source boundaries

Aether is an independent application. Vanta Studio is a technical reference only for studying patterns around media importing, metadata inspection, thumbnails, asset management, project persistence, storage, caching, and background processing.

**Do not port Vanta Studio source code, its compressor, compression UI, or unrelated implementation.** Aether must own its project model, editor, media pipeline, rendering engine, and UI.

## Build

Open `AetherEditor.xcodeproj` in Xcode and build the `AetherEditor` scheme for an iOS Simulator. The deployment target is iOS 16.0. The repository includes a GitHub Actions workflow for an automated simulator build on macOS runners.

A successful CI build is still required before this project should be considered build-verified.

## Documentation

- [AGENT.md](AGENT.md): mandatory engineering workflow and constraints.
- [TASK.md](TASK.md): active work and project task ledger.
- [Design.md](Design.md): product design overview.
- [docs/design.md](docs/design.md): detailed UI and interaction specification.
- [docs/architecture.md](docs/architecture.md): current architecture and boundaries.
- [docs/research.md](docs/research.md): FFX/AEP parsing and conversion research.
- [docs/testing.md](docs/testing.md): validation strategy.
- [docs/workflow.md](docs/workflow.md): development workflow.
- [docs/bugs-and-limitations.md](docs/bugs-and-limitations.md): known limitations.
- [docs/deployment.md](docs/deployment.md): build and release guidance.
- [docs/version-history.md](docs/version-history.md): project milestones.
