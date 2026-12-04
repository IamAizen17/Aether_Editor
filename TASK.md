# Aether Editor Task Plan

## Product constraints
- Minimum deployment target: iOS/iPadOS 16.0; support iPhone X and newer hardware that can run iOS 16, plus iPad.
- Use one SwiftUI codebase with adaptive layouts. Gate iOS 26+ visual enhancements behind availability checks; keep a complete iOS 16 fallback.
- Use XcodeGen through `project.yml`. Never commit a generated `.xcodeproj`.
- Keep active development on `test-flight` and update PR #2. The manual IPA workflow definition is also available on `main` so GitHub exposes workflow dispatch; choose `test-flight` in the branch selector to build that branch.
- Vanta Studio is a technical reference for media workflows only. Do not port its compressor, compression UI, or source code.
- Aether's UI is original, dark, professional, green-accented, and inspired by compact mobile editing workflows without copying another product.

## App shell and project setup
- [x] Launch into Home by default.
- [x] Add persistent bottom dock destinations: Home, New Project, Projects, Settings.
- [x] Add Home quick-create action and latest three projects.
- [x] Add first-project empty-state call to action.
- [x] Add a dismissible, non-full-screen New Project panel.
- [x] Add graphical aspect-ratio presets: 16:9, 9:16, 4:5, 1:1, 4:3 and Custom.
- [x] Add resolution options through 4K and frame rates through 120 FPS.
- [x] Persist composition background, dimensions and frame rate with each project.
- [x] Default unnamed projects to New Project and generate a unique numeric suffix when needed.
- [x] Add project defaults in Settings for future projects.
- [x] Add project search, sorting, date, aspect ratio, resolution, size, frame rate and action menu.
- [x] Add rename, duplicate, delete and manifest-only .aetherpjf export/import.
- [x] Add storage size, cache clearing, basic CPU stress check, patch notes, support links and language preference.
- [ ] Implement media-bundled .aetherpjf archives and media relinking on import.
- [ ] Implement After Effects .aep parsing and defined XML interchange formats.
- [ ] Add real media-derived project thumbnails.
- [ ] Add complete localized string catalogs and translated resources.

## Phase 0: Editor foundation
- [x] Establish XcodeGen project and SwiftUI app entry point.
- [x] Add shared dark/green design tokens and responsive editor preview.
- [x] Add the editor header with editable project title, project-settings sheet and export entry point.
- [x] Add the four-tab Format / Preview / Editing / Import settings panel and persist its configuration in project manifests.
- [x] Add composition grid/camera overlays, preview scale and quality selectors, layer-action and composition-view menus.
- [x] Add beat-marker placement and previous/next marker navigation for the active source player.
- [x] Redesign the timeline track list and bottom Shape / Media / Audio / Text / Elements / More dock.
- [ ] Implement the actual clip/layer timeline engine, editable playhead, clip operations, and real undo/redo.
- [ ] Complete physical iPhone/iPad review.

## Phase 1: Project and media foundation
- [x] Versioned project manifests, legacy migration, atomic writes and corrupt-manifest recovery.
- [x] Isolated media import, security-scoped access, path validation and rollback.
- [ ] Import progress, cancellation and duplicate detection.
- [ ] Asynchronous media metadata inspection and thumbnail generation.
- [ ] Asset relinking, missing-media recovery, storage cleanup and autosave recovery.

## Phase 2: Editing domain and timeline
- [ ] Composition, track, layer, clip, marker and media-reference models.
- [x] Persist per-project preview and editing preference settings with backward-compatible defaults.
- [ ] Connect preview quality and motion-blur settings to the renderer; connect snapping and gap-removal settings to timeline commands.
- [ ] Make composition duration derive from the furthest clip end and expand dynamically as clips are placed.
- [ ] Deterministic frame/timebase and tested frame conversion.
- [ ] Clip placement, trim, split, move, reorder, snapping and zoom.
- [ ] Undo/redo command history and autosave.
- [ ] Playback transport synchronized to composition time.

## Phase 3: Transform and animation
- [ ] Position, scale, rotation, anchor and opacity.
- [ ] Precision numeric/ruler controls and continuous position trackpad.
- [ ] Keyframe model, editing, interpolation and Bezier graph editor.

## Phase 4: Compositing and effects
- [ ] Metal composition renderer and blending.
- [ ] Effect browser, ordered effect stack and parameter inspectors.
- [ ] Fixture-tested FFX parsing/conversion; keep shader implementation internal.
- [ ] Masks, shapes, text, audio controls and nested compositions.

## Phase 5: Rendering and export
- [ ] Render graph, preview quality, frame scheduling and memory budgets.
- [ ] Export configuration, queue, progress, cancellation and recovery.
- [ ] Export history, crash-safe autosave and diagnostics.

## Phase 6: Release readiness
- [ ] Accessibility, localization, privacy and permission review.
- [ ] UI/integration tests and physical device matrix.
- [ ] Configure Apple signing and App Store Connect credentials for signed TestFlight builds.
- [ ] Verify signed archive and TestFlight upload only after credentials are configured.

## Current status
- The Home / New Project / Projects / Settings shell and project configuration surfaces are implemented on `test-flight`.
- Project import/export currently handles Aether manifests only; media bundling, AEP and generic XML remain unsupported.
- The latest editor-workspace changes are awaiting the current GitHub Actions simulator build and unit-test run.
- Active development branch: `test-flight`; active PR: #2.
