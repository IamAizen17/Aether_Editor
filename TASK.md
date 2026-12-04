# Aether Editor Task Ledger

This file is the durable project task tracker. Keep it current whenever work starts, changes scope, becomes blocked, or is completed. Do not mark a task complete without evidence.

## Status definitions

- **Planned:** accepted scope, not started.
- **In progress:** implementation or investigation has started.
- **Blocked:** cannot proceed; the blocker and required decision are recorded.
- **Implemented:** code exists, but required verification may still be incomplete.
- **Verified:** implementation and relevant checks passed; evidence is recorded.
- **Deferred:** intentionally postponed with a reason.

## Repository baseline

- [x] Confirm target repository: `IamAizen17/Aether_Editor`.
- [x] Confirm default branch: `main`.
- [x] Establish project documentation and agent workflow.
- [x] Inspect all existing branches and tracked files before app implementation.
- [x] Confirm the repository had no application source before this feature branch.
- [x] Create isolated implementation branch: `feature/aether-ios-foundation`.
- [x] Establish a native SwiftUI iOS/iPadOS app target with iOS 16.0 deployment target.
- [ ] Build and run the app with Xcode on a supported Apple development environment. The first compile exposed an invalid SwiftUI dismiss environment declaration in `EditorWorkspaceView`; this was corrected in commit `4d8f489`. A fresh CI result is still required.

## Product and platform decisions

- Minimum OS: iOS 16.0 and iPadOS 16.0.
- Device floor: iPhone X and newer, subject to the device's supported iOS version; iPad support is required.
- One native app/codebase with adaptive phone and tablet layouts.
- Newer OS features are progressive enhancements only. Core editing must remain usable on iOS/iPadOS 16.
- Aether owns its architecture, UI, project format, editor, and rendering implementation.
- Vanta Studio is a technical reference only. Do not port its source code, compressor, compression UI, or unrelated implementation.
- Vanta may inform independently implemented media import, metadata inspection, thumbnails, asset lifecycle, project persistence, storage, caching, and background-processing design.
- UI inspiration: Alight Motion and After Effects workflows, implemented with Aether's own visual identity.

## Phase 1: Product and UI specification

- [x] Record bottom contextual dock direction.
- [x] Record layer-tap contextual bottom sheet.
- [x] Record compact and dedicated transform modes.
- [x] Record expandable timeline modes.
- [x] Record precision ruler-style property controls.
- [ ] Complete responsive editor layout, gesture, accessibility, and panel specifications.

## Phase 2: Native application foundation

**Status: Implemented, not yet build-verified.**

- [x] Create Xcode project and SwiftUI app entry point.
- [x] Add iOS/iPadOS 16.0 deployment target and universal device family.
- [x] Add project library and create-project flow.
- [x] Define versioned project and media asset models.
- [x] Add JSON project persistence in Application Support.
- [x] Add document-picker media import for video, image, and audio.
- [x] Copy imported media into project-owned storage and persist asset metadata.
- [ ] Add unit tests for project serialization, storage, and media classification.
- [ ] Verify build and runtime on iOS 16 and a current iOS release.
- [ ] Verify adaptive iPad layout and orientation behavior.

## Phase 3: Media and project foundation

- [ ] Add metadata extraction, duration, dimensions, frame rate, and audio details.
- [ ] Add thumbnail generation and bounded thumbnail cache.
- [ ] Add media library filtering, sorting, relinking, and duplicate handling.
- [ ] Add project schema migrations, autosave, and recovery.
- [ ] Add import cancellation, progress, and robust partial-failure cleanup.
- [ ] Add media preview playback.

## Phase 4: Editing foundation

- [ ] Define composition, layer, track, keyframe, transform, and effect models.
- [ ] Define deterministic timeline timebase and frame/time conversion.
- [ ] Implement composition preview and rendering coordination.
- [ ] Implement layer selection and contextual bottom sheet.
- [ ] Implement bottom contextual dock and panel routing.
- [ ] Implement expandable timeline and playhead.
- [ ] Implement undo/redo command history and gesture arbitration.

## Phase 5: Transform and animation

- [ ] Implement compact transform inspector and dedicated workspace.
- [ ] Implement continuous position trackpad.
- [ ] Implement linked/independent scale, rotation, and anchor point.
- [ ] Implement precision ruler controls and exact numeric entry.
- [ ] Implement keyframes, value graph, velocity graph, and interpolation.
- [ ] Add deterministic math and UI interaction tests.

## Phase 6: Effects and interchange

- [ ] Build a sample corpus with provenance and hashes.
- [ ] Validate FFX variants, records, keyframes, and property mappings.
- [ ] Investigate AEP independently from FFX.
- [ ] Define a versioned Aether intermediate representation.
- [ ] Separate parsing, conversion, effect evaluation, and rendering.
- [ ] Report unsupported and approximated features explicitly.
- [ ] Implement and validate effect implementations individually.

## Phase 7: Export and release

- [ ] Define export profiles based on verified platform capabilities.
- [ ] Design Aether's own rendering/export pipeline.
- [ ] Evaluate existing encoding/compression work only as an optional integration after architecture and compatibility review. No Vanta compressor port.
- [ ] Implement queue, progress, cancellation, recovery, and diagnostics.
- [ ] Add CI validation and release-readiness checks.

## Active task

**Native app and media/project foundation**

- Status: Implemented, not build-verified.
- Branch: `feature/aether-ios-foundation`
- Commit: `4c7ae9d6b60951c8b3360f9303e9f0603f7a432c`
- Scope: SwiftUI app shell, project library, project model, JSON persistence, document-picker media import, project-owned media storage, and initial editor workspace.
- Next action: verify the latest commit with the macOS CI build, resolve any compiler/project errors, then add unit tests and media metadata extraction.

## Decision log

### 2026-12-04: Vanta Studio is a reference, not a code source

- **Decision:** Do not copy or port Vanta Studio implementation code. Build Aether independently.
- **Allowed reference areas:** media importing, metadata inspection, thumbnail generation, asset management, project persistence, storage, caching, and background-processing patterns.
- **Explicit exclusions:** Vanta compressor, compression UI, and unrelated Vanta code.
- **Reason:** Aether requires its own editing architecture and engine; Vanta is only a technical guide.

### 2026-12-04: Native Apple platform foundation

- **Decision:** Start with SwiftUI and an iOS/iPadOS 16.0 deployment target.
- **Reason:** The product is a native mobile editor and must retain compatibility with iPhone X-class devices where iOS 16 is the practical floor.
- **Consequence:** Newer system UI APIs require availability checks and older-system fallbacks. iPad layouts must be adaptive.
