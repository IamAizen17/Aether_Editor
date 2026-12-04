# Aether Editor Task Plan

## Product constraints
- Minimum deployment target: iOS/iPadOS 16.0; support iPhone X and newer hardware that can run iOS 16, plus iPad.
- Use one SwiftUI codebase with adaptive layouts. Gate iOS 26+ visual enhancements behind availability checks; keep a complete iOS 16 fallback.
- Use XcodeGen through `project.yml`. Never commit a generated `.xcodeproj`.
- Keep active development on `test-flight` and update PR #2 only.
- Vanta Studio is a technical reference for media workflows only. Do not port its compressor, compression UI, or source code.
- Aether Editor is proprietary and closed source. Do not add an open-source license.
- Keep engine implementation deferred until UI completion.

## App shell and project setup
- [x] Home, Projects, centered create action, AI Features and Settings dock.
- [x] Home quick-create action and latest three projects.
- [x] Recent-project labels update on a minute cadence and show "just now" for the first minute.
- [x] Project search, sorting, rename, duplicate, delete and manifest-only .aetherpjf export/import.
- [x] Project row tap opens the editor; project selection is a separate multi-select workflow.
- [x] Long-press project row opens contextual selection; context menu exposes project actions.
- [x] Multi-project selection dock with close and confirmed destructive bulk delete.
- [x] Import UI clearly distinguishes implemented .aetherpjf import from planned .aep support.
- [x] Keep the app dock anchored to the screen bottom while the Projects search keyboard is visible.
- [x] Add explicit keyboard dismissal and interactive scroll-to-dismiss for project search.
- [x] Add shared system colour picker and validated six-digit HEX entry to default, new-composition and project background controls.
- [x] Display named preset colours instead of raw HEX values in Settings.
- [x] Center the New Composition heading and apply the uppercase display typography.
- [x] Add Photos picker import for multiple images and videos, copied into project-owned media storage.
- [x] Settings redesign, proprietary license information, repository/help links and device information.
- [x] Add local CPU workload and Metal GPU compute diagnostics.
- [x] Add Device Information fields for device/model, OS, RAM, storage, thermals, processor, GPU and app version/build, with copy-report action.
- [ ] Validate diagnostics and device-information accuracy on physical iPhone and iPad hardware.
- [ ] Implement media-bundled .aetherpjf archives and media relinking on import.
- [ ] Implement After Effects .aep parsing and defined XML interchange formats.
- [ ] Add real media-derived project thumbnails.
- [ ] Add complete localized string catalogs and translated resources.

## UI completion
- [x] Rebuild the home dock with a centered create action and balanced destination spacing.
- [x] Make preview quality interactive and explain Auto, Full, Half, Quarter and Eighth.
- [x] Replace standard preview-setting sliders with custom Aether controls.
- [x] Show custom dimensions only when the composition aspect preset is Custom.
- [x] Persist the explicit aspect preset so custom dimensions remain custom even when their ratio matches a standard preset.
- [x] Add preview scale presets, pinch scaling, double-tap reset and a persisted scale lock.
- [x] Separate Main Camera selection from the future 3D Camera option.
- [x] Refresh timeline presentation with a layer rail, clip lanes and ruler. Clip editing and timeline zoom behavior remain engine work.
- [x] Add Aether Default, White, OLED Dark, Eye Protection and Custom appearance themes.
- [x] Replace the composition Media dock action with a Photos / Files import menu while retaining the direct Photos picker beside preview quality.
- [x] Reorder transport controls to Previous, Play/Pause, Next, with a separate marker control and spacing for Undo/Redo and full-screen preview.
- [x] Center the transport cluster independently of the left and right tool groups.
- [x] Remove the decorative ACTIVE COMPOSITION overlay from the preview canvas.
- [x] Connect ruler scrubbing to source playback time and keep the playhead fixed while ruler ticks, markers and layer lanes scroll beneath it.
- [x] Snap ruler scrubbing to composition frames and nearby manual markers.
- [x] Allow tapping the active layer or clip again to clear its selection, including when the layer is locked.
- [x] Add a full-screen composition preview action.
- [x] Remove the timeline add button and reduce layer-row and clip heights.
- [x] Replace the normal bottom dock with a compact three-row contextual panel when a layer is selected.
- [x] Add a selected-layer header with rename, 3D conversion entry, parenting entry, delete and overflow actions.
- [x] Add layer overflow UI for motion blur, lock, hide, solo, keyframe tracks, duplicate, copy/paste, layer order, labels, precompose, replace media, media information and audio extraction.
- [x] Implement layer rename, delete, duplicate, clipboard copy/paste, style-label copy/paste, layer reordering and media replacement.
- [ ] Finish review of Home, Projects, AI Features, Settings, Help and Support.
- [ ] Review multi-selection behavior, context menus and destructive confirmation on iPhone and iPad.
- [ ] Validate accessibility labels, Dynamic Type, VoiceOver and landscape layout.
- [ ] Complete physical iPhone/iPad UI review.

## Engine backlog (deferred until UI completion)
- [ ] Composition, track, layer, clip, marker and media-reference models.
- [ ] Deterministic frame/timebase and tested frame conversion.
- [ ] Clip placement, trim, split, move, snapping, zoom and playhead scrubbing.
- [ ] Implement clip cut-left, split-at-playhead, cut-right and speed changes.
- [ ] Implement layer volume/mute, audio extraction, and audio-track inspection.
- [ ] Persist layer visibility, solo, lock, motion blur, parenting, 3D state and keyframe-track visibility.
- [ ] Implement precomposition as a nested composition that replaces selected source layers with a single composition layer while preserving editable child layers.
- [ ] Implement marker model, marker editing, navigation and project persistence.
- [ ] Implement true compositing for multiple visible layers and solo/hide semantics.
- [ ] Project duration derived from the furthest clip end while preserving a user minimum.
- [ ] Undo/redo command history, autosave and crash recovery.
- [ ] Playback transport synchronized to composition time.
- [ ] Position, scale, rotation, anchor and opacity properties.
- [ ] Border/shadow, blending/opacity, shape editing, effects and presets property panels.
- [ ] Precision numeric/ruler controls and continuous position trackpad.
- [ ] Keyframe model, editing, interpolation and Bezier graph editor.
- [ ] Metal composition renderer, blending, render scheduling and preview quality.
- [ ] Effect browser, ordered effect stack, parameter inspectors, masks, shapes and text.
- [ ] Fixture-tested FFX parsing/conversion; keep shader implementation internal.
- [ ] Audio tracks, waveform generation, audio controls and beat detection.
- [ ] Export configuration, queue, progress, cancellation, recovery and export history.

## Media pipeline backlog
- [ ] Import progress, cancellation and duplicate detection.
- [ ] Asynchronous media metadata inspection and thumbnail generation.
- [ ] Waveform generation, preview caching and media relinking.
- [ ] Asset cleanup and missing-media recovery.

## Release readiness
- [ ] Accessibility, localization, privacy and permission review.
- [ ] UI/integration tests and physical device matrix.
- [ ] Configure Apple signing and App Store Connect credentials for signed TestFlight builds.
- [ ] Verify signed archive and TestFlight upload only after credentials are configured.

## Current status
- Menu and editor UI work remains the active priority. Engine implementation is intentionally deferred.
- The selected-layer panel and overflow menus are present. The ruler now scrubs the selected source player, snaps to frame boundaries/nearby markers, and scrolls the placeholder layer lanes beneath a fixed playhead. Real clip start/end timing, clip editing, audio controls, true layer compositing, and precomposition remain engine work.
- Project import currently supports Aether manifests only. After Effects .aep parsing and media bundling are not implemented.
- Active development branch: `test-flight`; active PR: #2.
