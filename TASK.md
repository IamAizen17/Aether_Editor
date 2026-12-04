# Aether Editor Task Plan

## Product constraints
- Minimum deployment target: iOS/iPadOS 16.0; support iPhone X and newer hardware that can run iOS 16, plus iPad.
- Use one SwiftUI codebase with adaptive layouts. Gate iOS 26+ visual enhancements behind availability checks; keep a complete iOS 16 fallback.
- Use XcodeGen through `project.yml`. Never commit a generated `.xcodeproj`.
- Work only on `test-flight` and update the existing PR #2. Do not reset or modify `main`.
- Vanta Studio is a technical reference for media workflows only. Do not port its compressor, compression UI, or source code.
- Aether's UI is original, dark, professional, green-accented, and inspired by compact mobile editing workflows without copying another product.

## Phase 0: Working application UI
**Goal:** Deliver a coherent, navigable app shell that can be built and exercised on iOS 16.

- [x] Establish XcodeGen project and SwiftUI app entry point.
- [x] Add shared dark/green design tokens.
- [x] Replace the starter project list with a polished project library, search, empty state, and project creation flow.
- [x] Build the editor top bar with project context, undo/redo affordances, and media import entry point.
- [x] Build a responsive preview workspace for phone portrait, phone landscape, and iPad layouts.
- [x] Add transport controls and a contextual bottom tool dock with real selection state.
- [x] Build a compact multi-track timeline shell with playhead, ruler, track rows, and expandable height.
- [x] Connect timeline selection to the media preview.
- [x] Preview imported images and provide AVPlayer-backed video/audio playback with frame timecode.
- [x] Validate project-owned media paths and preserve partial import failures for user feedback.
- [x] Ensure controls have accessibility labels and usable touch targets.
- [x] Validate the iOS 16 deployment target and run simulator build/tests in GitHub Actions.
- [ ] Review screenshots/runtime behavior on a physical iPhone and iPad before marking Phase 0 fully accepted.

**Acceptance criteria**
- A new user can launch the app, create a named project, open it, and return to the library.
- The editor has a recognizable preview, transport, timeline, and contextual tool dock.
- Import is reachable from the editor and imported assets appear in the timeline.
- Layout adapts without clipping at compact phone and regular iPad widths.
- No editor control is presented as working when it has no behavior; future capabilities are clearly disabled or marked.
- The app builds against iOS 16 APIs without relying on iOS 26-only components.

## Phase 1: Project and media foundation
- [x] Harden project persistence with schema versioning, legacy migration, atomic writes, and corrupt-manifest recovery.
- [x] Isolate media import from project persistence and preserve security-scoped access and partial-failure reporting.
- [ ] Add import progress, cancellation, and duplicate detection.
- [ ] Extract video/audio/image metadata asynchronously.
- [ ] Generate thumbnails and define bounded cache/invalidation behavior.
- [ ] Add asset relinking, missing-media recovery, storage usage, and safe project deletion.
- [x] Add tests for persistence, legacy migration, malformed project recovery, imports, and media path validation.
- [ ] Add tests for asset relinking.

## Phase 2: Editing domain and timeline
- [ ] Define composition, track, layer, clip, marker, and media-reference models.
- [ ] Define a deterministic rational frame/timebase and test frame conversion/rounding.
- [ ] Implement playhead, selection, clip placement, trim, split, move, reorder, snapping, and zoom.
- [ ] Add undo/redo command history and autosave/recovery.
- [ ] Add playback transport and preview synchronization.

## Phase 3: Transform and animation
- [ ] Add transform properties: position, scale, rotation, anchor, opacity, and dimensions.
- [ ] Add precision numeric/ruler controls and continuous position trackpad.
- [ ] Implement keyframe storage, selection, movement, deletion, and interpolation.
- [ ] Add graph/curve editor with Bezier handles and velocity/value views.
- [ ] Add gesture/accessibility alternatives and regression tests.

## Phase 4: Compositing and effects
- [ ] Define renderer contracts independently from SwiftUI.
- [ ] Implement Metal-backed composition and layer blending.
- [ ] Add effect browser, ordered effect stack, typed inspectors, and parameter animation.
- [ ] Build FFX parsing/conversion as a separate fixture-tested subsystem; keep shader implementation internal.
- [ ] Research AEP support independently and report unsupported features honestly.
- [ ] Add masks, shapes, text, audio controls, and nested compositions incrementally.

## Phase 5: Rendering, export, and recovery
- [ ] Implement render graph, preview quality levels, frame scheduling, and memory budgets.
- [ ] Implement export configuration, queue, progress, cancellation, and failure recovery.
- [ ] Add export history, project recovery, crash-safe autosave, and diagnostics.
- [ ] Benchmark on supported iPhone/iPad hardware before setting performance claims.

## Phase 6: Release readiness
- [ ] Complete accessibility, localization, privacy, and permission review.
- [ ] Add UI/integration tests for critical editing workflows.
- [ ] Configure optional Apple code signing and App Store Connect/TestFlight delivery secrets.
- [ ] Verify signed archive and TestFlight upload only after credentials are configured.
- [ ] Complete device matrix, memory-pressure, long-project, and export regression testing.

## Current status
- Phase 0 implementation and simulator validation are complete. Physical iPhone/iPad review remains open.
- Active phase: Phase 1, project and media foundation.
- Implemented: versioned project manifests, legacy migration, corrupt-manifest quarantine, isolated media importing, path validation, import rollback, and storage/import tests.
- Next action: implement asynchronous media metadata inspection and thumbnail generation.
- Branch: `test-flight`; active PR: #2.
