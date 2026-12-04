# Timeline and Editor Workspace Design

## Workspace hierarchy

1. Header: back navigation, editable project name, project settings, export.
2. Composition preview: aspect-correct canvas with optional camera-frame and thirds-grid overlays.
3. Transport and composition controls: undo/redo, preview quality, previous/next beat marker, play/pause with hold-to-loop, beat marker, layer actions, and composition view options.
4. Timeline: time ruler, layer labels, media clip rows and selection state.
5. Editing dock: Shape, Media, Audio, Text, Elements and More. More opens a compact secondary tool panel.

On wide layouts, the composition and timeline share the available horizontal space. On compact layouts, the composition, transport, timeline and editing dock stack vertically.

## Project settings panel

The panel is presented as a half-height sheet with expansion to large height. It has four tabs:

- Format: aspect ratio, custom dimensions, resolution, frame rate, composition duration and background.
- Preview: preview quality, composition motion blur, shutter angle, shutter phase, center exposure, samples per frame and adaptive limits.
- Editing: clip snapping, keyframe-on-all-layers, magnetic timeline and empty-gap removal.
- Import: After Effects FFX and Aether Preset entry points.

Project format, preview and editing preferences are serialized in the project manifest. Older manifests decode with defaults for these new settings.

## Timeline engine requirements

The current rows are media-layer placeholders, not clips with real timing. The next implementation must add explicit composition, layer, clip and marker models. Clip time must be frame-based and deterministic at the composition frame rate. The engine must then support clip placement, trim, split, move, reorder, snapping, gap removal, zoom, playhead scrubbing, selection, undo/redo and autosave.

Composition duration must be computed from the maximum clip end time, while retaining an optional user-defined minimum duration. It must never shrink below the end of existing content.

## Functional boundaries

Current session-level behaviour includes source-media preview playback, manual beat-marker placement/navigation, preview scale selection, grid/camera overlays, and the four-tab settings interface.

Not yet connected to a rendering or editing engine: preview-quality scaling, motion blur, shutter controls, timeline snapping, magnetic movement, keyframe propagation, gap removal, layer clipboard operations, presets, shape/text/vector tools and video export. The UI must continue to report unavailable operations honestly until their underlying systems exist.
