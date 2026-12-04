# Aether Editor Design

Aether is a mobile-first video and motion-graphics editor with a touch-optimized workflow and a professional compositing toolset.

## Design direction

- Interaction inspiration: Alight Motion's mobile editing workflow and contextual layer controls.
- Capability inspiration: desktop compositing and animation applications, including After Effects.
- Visual identity: original Aether styling, AMOLED dark surfaces, restrained emerald accents, and precision blue interaction indicators where useful.
- Primary design goal: expose advanced controls without turning the mobile editor into a crowded desktop interface.

## Approved interaction decisions

1. A bottom contextual dock is the primary editing navigation.
2. Tapping a timeline layer opens a contextual bottom sheet, based on the user's first supplied reference.
3. Transform offers both compact inline controls and a dedicated workspace.
4. The timeline supports compact, expanded, and full-screen modes.
5. Property sliders use a ruler/tick-mark design with a fixed center indicator, based on the user's second supplied reference.
6. Transform includes a continuous position trackpad, linked/independent scale, rotation, and anchor-point controls.

## Detailed specification

The full UI specification, interaction states, panel inventory, and acceptance criteria are maintained in [docs/design.md](docs/design.md).

## Recent UI refinements

- The home dock uses a five-slot layout with a centered create action and equal navigation targets.
- Media import is routed through a Photos / Files source menu. Replacing media asks for the same source choice; the separate Photos shortcut beside preview quality is removed.
- Composition preview quality is selected from the top-right composition control. Preview settings explain Auto, Full, Half, Quarter and Eighth in terms of preview workload and relative resolution.
- Composition zoom supports 25%, 50%, 75%, 100% and 200%, pinch adjustment, double-tap reset and a project-level lock in Preview settings.
- The camera menu is reserved for Main Camera and a future 3D Camera. The 3D entry remains unavailable until camera/render support is implemented.
- Custom width and height inputs are shown only for the Custom aspect preset.
- Preview parameter controls use a custom ruler/tick interaction instead of the default system slider.
- Appearance presets include Aether Default, White Theme, OLED-oriented Dark Theme, Eye Protection and Custom interface colours.
- The timeline uses persisted frame-based clips and markers. Ruler ticks, marker guides and every clip lane share one frame-to-pixel transform, so all tracks move together under a fixed playhead. Marker controls toggle one marker per composition frame and show a lit state when the playhead is on a marker. Each marker stores its frame index; timecode and horizontal position are derived from frame rate and timeline scale.
- Timeline clips have independent composition start frames, source in-frames, duration frames, track indices and playback rates. A layer can contain multiple segments. Frame-based move, trim, split and snapping primitives are in the engine. Imported video/audio clip durations are inspected asynchronously. Interactive clip gestures, image hold-duration controls, multi-track composition playback, decoded-frame cache prefetch and memory-pressure handling remain in progress.

## Selected-layer workflow

- Selecting a timeline layer replaces the composition dock with a compact three-row action panel.
- Row 1: Speed for video/audio, Cut From Left, Split From Center, Cut From Right, and Volume for video/audio.
- Row 2: Border & Shadow, Blending & Opacity, and Edit Shape.
- Row 3: Move & Transform, Presets, and Effects.
- The selected-layer header contains Back to Composition, a renameable layer title, Convert to 3D, Parenting, Delete, and an overflow menu.
- The overflow menu includes Motion Blur, Lock, Hide, Solo, keyframe-track visibility, Duplicate, Copy/Paste Layer, Copy/Paste Style, Bring Forward/Downward, colour Label, Precompose, Replace Media, Media Information, Extract Audio, Pull Layer to Playhead, and Layer Settings.
- Layer copy/paste duplicates the layer reference while sharing its project-owned media file. Deleting one duplicate must not remove a media file still referenced by another layer.
- Per-layer label colours are stored in the project manifest and tint each layer's timeline clip. Keyframe-track display is currently a visual placeholder until the keyframe engine exists.
- Precompose follows the After Effects model: selected layers become children of a new nested composition, and the parent composition receives one precomp layer in their place. Opening the precomp exposes the original child layers.
- Clip move/trim/split primitives exist in the engine model but are not yet exposed as timeline gestures. Speed/volume processing, true solo compositing, persistent layer switches, parenting, 3D conversion, keyframes, precomposition and audio extraction remain engine work. Markers are stored in the project manifest and toggle at the current composition frame. Their timecode and timeline position are derived rather than stored as pixel coordinates.

## Design status

These are product and UI requirements, not claims about implemented application functionality. Each interaction must be validated against the actual app architecture and target devices before release.


## Selected-layer and preview interaction
The selected-layer tool palette is presented as a floating material panel over the editor instead of participating in the main vertical layout. Selecting a single layer filters the timeline to that layer. Multi-selection mode temporarily restores all layers for selection; when selection is complete, the timeline narrows to the selected set.

The multi-selection header uses icon-only commands for precompose, precompose with matte, precompose while excluding the top layer, parenting, deletion, and overflow actions. The bottom panel contains a translucent selection summary and a separate action surface for pull-to-playhead, spacing-preserving pull, and edge/center alignment.

Full-screen preview is a dedicated dark presentation with composition metadata, preview-quality selection, transport controls, a prominent play/pause button, and a time scrubber. A downward swipe dismisses it. Timeline expansion is spring-animated and capped at a partial workspace height.

## Matte behavior
After Effects track mattes use the matte layer's alpha or luminance channel to control the transparency of the fill layer. A matte normally applies to the layer directly beneath it; to apply one matte to a group, precompose the target layers and apply the matte to the resulting precomp. Therefore:
- **Precompose with Mask**: precompose the selected fill layers, keep the topmost selected layer outside the new composition, and link it as the precomp's matte.
- **Precompose excluding top layer**: precompose the selected layers below the topmost one, leaving the topmost layer outside as an ordinary, unlinked layer.


## Engine architecture update

Apple GPU rendering uses Metal, not OpenGL ES. OpenGL ES was deprecated on iOS 12; the renderer uses a Metal-backed Core Image context for the first effect pipeline. The first effect is a zoom-style radial blur. CPU diagnostics use the same effect renderer with Core Image's software context, so CPU and GPU measurements exercise the same input and effect path.

The composition compositor now resolves media, images, shapes, text, nested precompositions, layer transforms, keyframe evaluation, mattes and per-layer effects. Adjustment layers apply their effect stack to the composite accumulated beneath them. This is an initial composition renderer, not yet a real-time audio/video playback engine.

## Elements and text

The Elements panel exposes Null, Adjustment Layer, Empty Group, Project, Auto Caption and Camera. Project import creates a nested group in the active composition and offers media inclusion. Null, group and camera elements currently provide layer/control structures; full parenting, child-group editing and 3D camera behavior remain incomplete. Auto Caption is reserved for a future Whisper runtime.

Text layers persist font size, colour, bold/italic, alignment, letter spacing, line spacing and shadow settings. The layer settings panel exposes these controls and the composition renderer uses the stored style. Font family selection, rich text runs, glyph animation and advanced text layout remain future work.

## Vector and effect panels

Vector Drawing has its own sheet with direct point drawing, a compact trackpad input and SVG/PSD import entry points. Point-based path creation and basic SVG coordinate import are available. Full SVG command/style/group parsing and layered PSD channel decoding are not yet implemented.

Effects are stored per layer. The first effect is Radial Blur, implemented using Core Image's CIZoomBlur filter through Metal when a Metal device is available. This is a zoom-style radial blur approximation, not a custom multi-pass radial convolution shader. Adjustment layers apply their enabled effect stack to lower composited tracks.

## Project package format

.aetherpjf version 1 is a custom encrypted container. It derives a 256-bit key from the export password with PBKDF2-HMAC-SHA256 (200,000 iterations), uses a random salt, and encrypts/authenticates the serialized project and optional media payload with AES-GCM. Import requires the password and authenticates the payload before project storage is changed. Media inclusion is optional; omitting media also removes media-backed layers and clips from the exported copy while leaving the source project untouched.
