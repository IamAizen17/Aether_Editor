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

The editor uses explicit frame-based composition, layer, clip and marker models. The scheduler resolves simultaneous visible layers, clip gaps, source-in, playback rate and nested composition frame-rate conversion. Layer ordering is deterministic and shared by the preview compositor and export. Clip drag/trim gestures, snapping/ripple behavior, undo/redo and full edit history remain incomplete.

The composition preview uses an asynchronous frame-cache publication path. Exact and nearest cached frames are decoded off the main actor, and nearest-frame selection uses a per-composition sorted frame index. Render and cache intervals are signposted for Instruments. The compositor assembles transforms, opacity, shadows, mattes and blend modes in a CIImage graph, then materializes one final CGImage. Package effects are batched per layer into one Metal command buffer.

Composition duration must be computed from the maximum clip end time, while retaining an optional user-defined minimum duration. It must never shrink below the end of existing content.

## Functional boundaries

Current connected behavior includes composition-level frame scheduling, nested precomposition, transforms, opacity, mattes, blend modes, shape/text rendering, per-layer effects, preview-quality scaling, Auto quality adaptation, source-frame tolerance selection, synchronized multi-track audio scheduling and composition export. Motion blur, advanced snapping/ripple edits, full keyframe graph editing, undo/redo, full SVG/PSD interchange and physical-device performance qualification remain incomplete.

Preview uses BGRA8Unorm for Metal package textures; final/export uses RGBA16Float. The low-memory path retains conservative CIContext caching, cache count/byte limits and texture-pool budgets for devices with 4 GB RAM or less. These settings include iPhone X-class devices.
