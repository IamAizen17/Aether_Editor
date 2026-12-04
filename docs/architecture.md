# Architecture and Technical Decisions

## Current implementation

Aether is a native SwiftUI iOS/iPadOS application.

- Xcode project: `AetherEditor.xcodeproj`
- App entry point: `AetherEditor/AetherEditorApp.swift`
- Minimum deployment target: iOS/iPadOS 16.0
- Device family: iPhone and iPad
- Language: Swift, using SwiftUI and Foundation
- Project persistence: versioned Codable JSON manifests in Application Support
- Imported media: copied into project-owned storage
- CI: GitHub Actions macOS simulator build

The first implementation is an application shell and media/project foundation. It is not yet a functioning non-linear editor. Rendering, playback, timeline editing, effects, animation, and export are not implemented.

## Source layout

```
AetherEditor/
├── AetherEditorApp.swift
├── Models/
│   ├── EditorProject.swift
│   └── MediaAsset.swift
├── Services/
│   ├── MediaImporter.swift
│   └── ProjectStore.swift
└── Views/
    ├── ProjectLibraryView.swift
    └── EditorWorkspaceView.swift
```

## Ownership boundaries

Aether owns its complete implementation: application shell, project format, media pipeline, editor model, rendering, effects, and export.

Vanta Studio is a technical reference only. Its implementation code, compressor, compression UI, and unrelated code must not be ported. Its workflows may be studied for media import, metadata inspection, thumbnail generation, asset lifecycle, project persistence, storage, caching, and background processing. Implement those capabilities independently using Aether's own models and services.

## Planned logical boundaries

1. **Application shell:** navigation, lifecycle, settings, and workspace routing.
2. **Editor UI:** preview, dock, contextual sheet, timeline, inspectors, and gestures.
3. **Project domain:** composition, layers, tracks, media references, effects, keyframes, and project operations.
4. **Animation engine:** deterministic timebase, interpolation, keyframe evaluation, and transform math.
5. **Media pipeline:** import, metadata, decode, thumbnail generation, audio, and bounded cache.
6. **Rendering engine:** composition evaluation, effect graph, GPU/CPU execution, and preview.
7. **Interchange:** FFX/AEP parsing, semantic mapping, intermediate representation, and conversion diagnostics.
8. **Export engine:** frame production, audio muxing, encoding, progress, cancellation, and recovery.
9. **Persistence:** project schema, migrations, autosave, recovery, and asset management.

Keep parsing, semantic conversion, effect evaluation, preview rendering, and final export separate so each can be tested independently.

## Current domain models

- `EditorProject`: project identity, name, timestamps, schema version, and media references.
- `MediaAsset`: identity, display name, project-relative filename, media kind, file size, and import timestamp.

These models are deliberately minimal. Composition, layer, track, transform, keyframe, effect, and export models have not yet been implemented.

## Important implementation gaps

- Project manifest migration and corruption recovery.
- Atomic/robust media import with cancellation and partial-failure cleanup.
- Media metadata extraction and validation.
- Thumbnail generation and cache eviction.
- Media relinking and duplicate detection.
- Autosave and recovery.
- Playback and preview rendering.
- Composition and timeline domain models.
- Rendering and export backends.
- Automated unit, integration, and UI tests.

## Decision record

| Decision | Status | Notes |
|---|---|---|
| SwiftUI native application | Implemented | iOS/iPadOS project target |
| iOS/iPadOS 16.0 minimum | Configured | Requires Xcode build/device verification |
| Universal iPhone/iPad | Configured | Adaptive layouts remain to be verified |
| JSON project manifests | Implemented | Schema version field; migrations pending |
| Project-owned media storage | Implemented | File copying and basic asset records |
| Bottom contextual dock | Accepted | Product UI decision |
| Layer-tap contextual bottom sheet | Accepted | Not implemented |
| Compact + dedicated transform | Accepted | Not implemented |
| Expandable timeline | Accepted | Not implemented |
| Precision ruler controls | Accepted | Not implemented |
| Preview/rendering backend | Unknown | Requires design and implementation |
| Project interchange format | Planned | Versioned schema and migration strategy required |
| Export backend | Unknown | Must be designed independently |
