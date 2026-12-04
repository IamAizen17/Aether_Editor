# Aether Editor Task Tracker

## Current milestone: Native app and project foundation

- [x] Establish the single development branch `test-flight` from `main`.
- [x] Use XcodeGen via `project.yml`; do not commit an Xcode project.
- [x] Add a modular SwiftUI application structure.
- [x] Add initial project model and JSON persistence.
- [x] Add app-owned media import for video, image and audio.
- [x] Add a starter project library and editing workspace.
- [x] Add GitHub Actions simulator validation and unsigned IPA packaging workflows.
- [ ] Confirm first simulator build and XCTest workflow succeeds.
- [ ] Confirm first unsigned IPA workflow produces a verified artifact.

## Next milestones

### Media foundation
- [ ] Extract media inspection into an isolated service.
- [ ] Add thumbnail generation and cache invalidation.
- [ ] Add import progress, cancellation and duplicate handling.
- [ ] Add project asset relinking and missing-file recovery.
- [ ] Add storage usage and safe project deletion.

### Editing foundation
- [ ] Define composition, track, layer and clip domain models.
- [ ] Implement timeline timebase and frame-accurate playhead.
- [ ] Add preview playback and transport controls.
- [ ] Add transform properties and keyframe model.
- [ ] Add autosave and project recovery.

### Rendering and effects
- [ ] Define renderer contracts independent of SwiftUI.
- [ ] Add Metal-backed composition renderer after model contracts stabilize.
- [ ] Add effect stack and preset architecture.
- [ ] Research and implement FFX parsing as a separate validated subsystem.
- [ ] Research AEP support; do not claim compatibility before implementation and fixtures pass.

## Non-negotiable constraints

- iOS/iPadOS 16.0 minimum; iPhone and iPad support.
- XcodeGen spec is committed; generated `.xcodeproj` is not.
- One working branch and one PR, maintained until owner requests otherwise.
- Never reset or rewrite `main`.
- Vanta is a technical reference only. No Vanta code or compressor is ported.
