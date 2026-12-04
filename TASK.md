# Aether Editor Task Plan

## Product constraints
- Minimum deployment target: iOS/iPadOS 16.0; support iPhone X and newer hardware that can run iOS 16, plus iPad.
- Use one SwiftUI codebase with adaptive layouts. Gate iOS 26+ visual enhancements behind availability checks; keep a complete iOS 16 fallback.
- Use XcodeGen through `project.yml`. Never commit a generated `.xcodeproj`.
- Keep active development on `test-flight` and update PR #2 only.
- Vanta Studio is a technical reference for media workflows only. Do not port its compressor, compression UI, or source code.
- Aether Editor is proprietary and closed source. Do not add an open-source license.
- Engine implementation is active; prioritize the frame-based composition timeline and playback pipeline over UI-only placeholders.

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
- [x] Implement password-encrypted .aetherpjf packages with optional media bundling and authenticated import.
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
- [x] Replace the composition Media dock action with a Photos / Files import menu and remove the separate Photos shortcut beside preview quality.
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

## Engine implementation
- [x] Add persisted frame-based timeline clip and marker models with backward-compatible project decoding.
- [ ] Replace the selected-source preview with a composition-level multi-track playback engine.
- [x] Deterministic frame/timebase and tested frame conversion.
- [x] Add frame-based clip placement data, trim/split/move primitives, shared timeline scrolling and playhead scrubbing.
- [x] Render multiple clip segments on each layer using one shared ruler/playhead transform.
- [ ] Wire clip drag/trim gestures, edge snapping, magnetic ripple edits and timeline zoom to the engine.
- [ ] Implement clip cut-left, split-at-playhead, cut-right and speed changes.
- [ ] Implement layer volume/mute, audio extraction, and audio-track inspection.
- [ ] Persist layer visibility, solo, lock, motion blur, parenting, 3D state and keyframe-track visibility.
- [ ] Implement precomposition as a nested composition that replaces selected source layers with a single composition layer while preserving editable child layers.
- [x] Persist frame-addressed markers; add/remove at the current playhead frame and navigate between markers.
- [ ] Add marker labels, colours, contextual editing and marker inspector.
- [ ] Implement true compositing for multiple visible layers and solo/hide semantics.
- [ ] Project duration derived from the furthest clip end while preserving a user minimum.
- [ ] Undo/redo command history, autosave and crash recovery.
- [x] Synchronize selected-source playback to its clip start, source in-frame and playback rate.
- [ ] Build composition-level playback scheduling across simultaneous tracks.
- [ ] Position, scale, rotation, anchor and opacity properties.
- [ ] Add AE-compatible 3D transform model: XYZ position/anchor/scale, orientation, independent X/Y/Z rotation, axis mode, camera-space projection and keyframe mapping.
- [ ] Border/shadow, blending/opacity, shape editing, effects and presets property panels.
- [ ] Precision numeric/ruler controls and continuous position trackpad.
- [x] Add persisted keyframe models, interpolation evaluation and keyframe capture/track display.
- [ ] Add draggable keyframe editing and Bezier graph editor.
- [x] Add Metal-backed Core Image effect rendering and a multi-layer composition compositor foundation.
- [ ] Complete live playback scheduling, blending modes, render scheduling and adaptive preview quality.
- [x] Make composition preview render resolution follow Auto/Full/Half/Quarter/Eighth quality tiers.
- [x] Reduce decoded-frame prefetch resolution to 540 px to lower CPU, memory and decode pressure.
- [x] Coalesce immediate composition preview renders during timeline scrubbing to avoid rendering every transient seek.
- [x] Reduce decoded-frame memory budget and JPEG cache encoding cost for lower-memory devices.
- [x] Add persisted effect stack, Radial/Zoom Blur control, shape and text layer models, vector point drawing and text styling controls.
- [x] Add a central effect category catalogue and category-filtered effect library.
- [ ] Complete advanced masks, SVG command coverage, layered PSD import, text typography and effect graph.
- [x] Define the versioned .aethereffect directory-package manifest and strict metadata validation.
- [x] Add bounded package loading, path/symlink checks, Metal kernel compilation validation and staged installation.
- [ ] Integrate installed package effects into the effect library, parameter controls, composition renderer and export pipeline.
- [ ] Add package-backed effects as persistent entries in the ordered layer effect stack, including enable/disable, reorder, duplicate and remove.
- [ ] Add a single-file .aethereffect archive transport and package signing/trust policy.
- [ ] Fixture-tested FFX parsing/conversion; keep shader implementation internal.
- [ ] Implement first conservative FFX transform parser for 2D/3D transform properties and apply recognized values/keyframes on import.
- [ ] Add Twixtor-style temporal retiming effect with documented controls; do not claim compatibility with RE:Vision's proprietary optical-flow implementation.
- [ ] Audio tracks, waveform generation, audio controls and beat detection.
- [ ] Export configuration, queue, progress, cancellation, recovery and export history.

## Media pipeline backlog
- [ ] Import progress, cancellation and duplicate detection.
- [x] Asynchronously inspect video/audio source durations and populate imported clip lengths in composition frames.
- [ ] Add asynchronous thumbnail generation and image duration/hold controls.
- [x] Add a bounded decoded CVPixelBuffer cache fed by AVPlayerItemVideoOutput for video preview frames.
- [x] Add idle frame prefetch, bounded cache pruning, memory-pressure cleanup and precomposition disk caching.
- [ ] Add waveform generation and missing-media relinking.
- [ ] Asset cleanup and missing-media recovery.

## Release readiness
- [ ] Accessibility, localization, privacy and permission review.
- [ ] UI/integration tests and physical device matrix.
- [ ] Configure Apple signing and App Store Connect credentials for signed TestFlight builds.
- [ ] Verify signed archive and TestFlight upload only after credentials are configured.

## Current status
- The project has transitioned into engine development. Frame-based timeline, decoded-video-cache and Phase 1 rendering-foundation work are active. The next engine milestone is composition playback scheduling.
- The timeline now persists frame-addressed clips and markers, uses tested frame/timebase primitives, supports clip move/trim/split operations in the model layer, and renders multiple clip segments per layer under a shared playhead transform. Marker toggling and navigation are frame-based. Selected-source playback maps through clip source-in and playback-rate values; AVPlayerItemVideoOutput feeds a bounded decoded-frame cache used by the preview, and imported video/audio durations are inspected asynchronously. Multi-track playback, cache prefetch/memory-pressure policy, interactive clip gestures, image hold-duration controls, audio mixing, compositing and precomposition remain in progress.
- Project import currently supports Aether manifests only. After Effects .aep parsing and media bundling are not implemented.
- Active development branch: `test-flight`; active PR: #2.


## Editor interaction and multi-selection pass
- [x] Selecting one layer filters the timeline to that layer; deselecting restores the full layer list.
- [x] Multi-select mode exposes all layers and supports adding/removing layers from the selection.
- [x] Multi-selection header and floating action dock with select-all, clear, done, pull-to-playhead, spacing-preserving pull, and left/center/right alignment.
- [x] Layer action palette floats over the workspace instead of consuming a permanent layout row.
- [x] Full-screen preview has a dedicated playback interface and dismisses with a downward swipe.
- [x] Timeline expansion animates to a capped partial-height workspace rather than occupying the entire screen.
- [x] Nested composition graph, editable precompositions, and parent-composition navigation.
- [x] Alpha/luma track-matte relationships and transformed matte compositing.
- [x] Null parenting, group hierarchy, cycle prevention, and inherited transform evaluation.


## Engine progress: 2026-12-04

- [x] Add encrypted .aetherpjf export/import. The package uses a password-derived key (PBKDF2-HMAC-SHA256, 200,000 rounds) and AES-256-GCM authenticated encryption. Passwords are never stored in the package.
- [x] Let users include or omit imported media during export. Import verifies the authentication tag before writing project files and rejects unsafe or missing media paths.
- [x] Import another saved project into the active composition as a nested project group, with an Include Media toggle and copied media paths.
- [x] Add Elements panel entries for Null, Adjustment Layer, Empty Group, Project, Auto Caption and Camera. Auto Caption remains disabled until the Whisper model/runtime is integrated.
- [x] Add vector drawing surface and trackpad point capture, plus a basic SVG point/path import entry.
- [x] Add persisted text styling controls for font size, colour, weight, italic, alignment, letter spacing and shadow.
- [x] Add an ordered per-layer effect model and first Radial/Zoom Blur effect using Core Image backed by a Metal CIContext.
- [x] Apply adjustment-layer effects to the already-composited lower tracks during composition rendering.
- [x] Route CPU and GPU diagnostics through the effect renderer and add a bounded memory-allocation assessment with preview-quality recommendation.
- [ ] Implement full SVG path command/style/group import and true layered PSD decoding.
- [ ] Integrate the Whisper transcription model, caption timing and editable caption tracks.
- [ ] Add null parenting, group child management, camera transforms and full adjustment-layer property semantics.
- [ ] Connect the compositor to a real-time multi-track audio/video playback clock and export pipeline.


## Timeline, composition preview and cache
- [x] Make the ruler and main timeline surface draggable with a consistent left-drag/left-content direction.
- [x] Drag clips directly, snap to nearby clip boundaries and markers, and support playhead-based trim-in, trim-out and split.
- [x] Display selected-layer keyframes at frame positions and capture transform keyframes with selectable easing.
- [x] Add custom transform controls, shape sizing/fill controls and editable text styling.
- [x] Render active compositions from multiple visual layers, including media, shapes, text, nested precompositions, mattes, parenting and adjustment effects.
- [x] Add the Cache Frames When Idle setting. Pre-render the active composition and nested groups ahead of the playhead, reuse decoded source frames, and prune stale frame ranges.
- [x] Invalidate precomposition caches when the composition revision changes. Clear preview caches when the project closes, when the app enters the background, and at app launch.
- [ ] Real-time multi-track audio mixing and synchronized video playback.
- [ ] Full export pipeline using the composition renderer, including audio mixdown.
- [ ] Graph Editor with editable Bezier handles, keyframe selection/move/copy/paste and spatial motion paths.
- [ ] Frame blending, motion blur, 3D camera projection, full vector path editing and expanded effect graph.


## Rendering foundation: Phase 1

- [x] Add a shared render context that selects the CPU or Metal-backed Core Image backend and carries frame and output-size metadata.
- [x] Centralize Metal device, command queue, Core Image contexts, shader compiler, compute dispatcher, pipeline cache and texture pool ownership.
- [x] Add an ordered render graph and a composition-independent render executor for CIImage processing.
- [x] Route built-in layer effects through the render graph without changing their persisted effect models or parameter ranges.
- [x] Add Metal shader compilation, compute-pipeline caching, byte- and count-bounded reusable texture allocation, and compute dispatch primitives.
- [x] Add unit coverage for render-node ordering, render output dimensions and CPU fallback when Metal is unavailable.
- [ ] Validate the new rendering foundation with the iOS Simulator workflow and resolve all compiler/test failures. The first run failed on a Swift initializer function-reference mismatch in MetalDeviceManager; fixed on 2026-12-04 and awaiting rerun.
- [ ] Connect package-backed Metal kernels to the render graph with an explicit, versioned shader input/output contract.
- [ ] Add GPU texture conversion and render-target integration for package effects.
- [ ] Add render-graph scheduling, cancellation and resource lifetime instrumentation before moving composition playback onto it.

Phase 1 establishes the reusable rendering services and routes the existing built-in Core Image effects through an ordered graph. It does not yet execute third-party .aethereffect kernels or replace the current UIKit-based composition compositor. Package-kernel execution and full composition renderer migration remain separate integration milestones.


### Phase 1 repair status (2026-12-04)
- The initial Phase 1 simulator run failed during Swift compilation: `MetalTexturePool.init(device:)` could not be inferred when passed as a function reference because the initializer also accepts a defaulted pool-capacity argument.
- Replaced the initializer reference with an explicit closure in `RenderContext.swift`.
- Next action: rerun PR #2 simulator build/tests, inspect any further compiler or test failures, and only mark validation complete after a successful run.

- [x] Add a Metal integration test that compiles a compute kernel, creates and reuses its pipeline, dispatches work, and verifies texture reuse (simulator validation pending).
