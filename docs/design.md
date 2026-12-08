# Aether Editor UI and Interaction Specification

## 1. Product experience

Aether is a touch-first mobile video and motion-graphics editor. Its interaction model takes inspiration from Alight Motion's compact, contextual editing workflow while supporting more advanced compositing, animation, and effect workflows associated with desktop editors.

Aether must maintain its own visual identity, layout decisions, icons, assets, and implementation. References are behavioral and stylistic guidance, not instructions to reproduce proprietary artwork or source code.

## 2. Visual system

### Surfaces and color

- Main canvas: near-black AMOLED surface.
- Panels: dark charcoal, separated through subtle surface contrast and borders.
- Main accent: emerald green for active tools, confirmations, and selection states.
- Precision interaction accent: electric blue may be used for ruler indicators, numeric values, keyframe selection, and transform handles, following the supplied slider reference.
- Text: high-contrast primary text, muted secondary labels, and clear disabled states.
- Avoid excessive gradients, large decorative cards, and unnecessary visual chrome in the editor.

Exact tokens should be centralized in the design system after the UI framework is confirmed.

### Layout principles

- Prioritize the composition preview and timeline.
- Keep primary editing actions reachable near the bottom.
- Use contextual panels instead of permanently displaying every property.
- Respect device safe areas, system bars, keyboard, and home indicator.
- Adapt to portrait and landscape without assuming one fixed screen size.
- Provide compact, expanded, and dedicated views for complex tools.

## 3. Main editor structure

The editor consists of:

1. Top project bar: back/navigation, project title, undo, redo, project options, and export.
2. Composition preview: rendered frame, selection bounds, transform handles, guides, and preview controls.
3. Playback strip: play/pause, previous/next frame or keyframe, time display, and useful editor actions.
4. Timeline: ruler, playhead, tracks, layer headers, keyframes, markers, and timeline controls.
5. Bottom contextual dock: primary tool navigation.
6. Contextual property surface: controls for the selected tool, layer, or property.

The vertical allocation is adaptive. The timeline can grow or shrink; the preview should remain usable and not be pushed into an unusable sliver.

## 4. Layer selection bottom sheet

### Trigger

Tapping a layer row or its visible clip selects that layer and opens the contextual bottom sheet. Selection must be reflected in the timeline and composition preview.

### Appearance

Follow the user's supplied first reference:

- Dark rounded sheet anchored to the bottom edge.
- Visible drag handle centered at the top.
- Compact top action row with close/dismiss, timing/speed or layer-level action where applicable, alignment/distribution actions, and audio action where relevant.
- Grid of large icon-and-label actions.
- High contrast, simple line icons, compact spacing, and no oversized decorative cards.

### Initial action inventory

- Border and Shadow.
- Blending and Opacity.
- Move and Transform.
- Motion Sculpt (subject to technical feasibility and a clear product definition).
- Edit Shape (for supported shape layers).
- Presets.
- Effects.
- Additional actions may appear through a More/overflow destination rather than crowding the primary sheet.

The action inventory is layer-type-aware. For example, audio-only actions should not appear as active controls for a shape layer. Unsupported actions must be hidden or clearly disabled with an explanation.

### States and gestures

- Compact: initial contextual action sheet.
- Expanded: additional properties and controls for the selected action.
- Dedicated: full workspace for complex tools such as Transform, Graph Editor, or Effects.
- Drag handle changes sheet height.
- A downward drag dismisses or collapses according to the current state.
- Tapping outside may dismiss only when doing so will not lose an active edit.
- Sheet drag gestures must not conflict with timeline scrolling or preview gestures.
- Preserve selected layer and playhead when opening/closing the sheet.

## 5. Bottom contextual dock

The dock is the primary tool switcher and stays at the bottom of the editing environment.

Initial tools:
- Select.
- Move.
- Transform.
- Effects.
- Text.
- Layers.

Additional tools may be available through a secondary/scrollable tool area:
- Media.
- Shape.
- Mask.
- Audio.
- Camera.
- Draw.
- Particles.
- More.

Behavior:
- Tapping a dock item changes the active tool/context.
- Selecting a tool must not reset project state, selection, or playhead.
- The active tool has a clear selected state.
- Secondary actions are contextual, not permanently visible.
- The dock must adapt to narrow widths and larger accessibility text.
- Tool availability may depend on selected layer type and project capabilities.

## 6. Transform system

Transform has two complementary modes.

### 6.1 Compact transform inspector

Use within the contextual property surface. It exposes the common properties without taking over the editor:

- Position X and Y.
- Width and height or scale X and Y, with clear distinction between dimensions and scale.
- Aspect/link toggle.
- Rotation.
- Anchor point.
- Keyframe affordances per animatable property.
- Reset per property and reset all.
- Expand-to-dedicated-workspace action.

### 6.2 Dedicated Transform workspace

Provides precise spatial editing:

- Continuous touch position trackpad.
- Numeric X/Y entry.
- Linked and independent scale.
- Rotation ruler and optional dial.
- Anchor-point editing.
- Composition-space handles and guides.
- Snapping and adjustable sensitivity.
- Fine/coarse movement modes.
- Keyframe controls for each supported property.
- Reset and copy/paste transform values.

Trackpad requirements:
- Continuous drag input, not only four directional buttons.
- Configurable sensitivity and fine adjustment.
- Stable coordinate mapping to composition space.
- Clear behavior for one-finger and multi-finger gestures.
- No accidental conflict with preview pan/zoom or sheet resizing.
- Optional directional nudges as an accessible alternative.

## 7. Precision ruler controls

The user's second supplied reference defines the intended property-slider appearance.

### Visual requirements

- Horizontal ruler with evenly spaced minor tick marks and stronger major ticks.
- Fixed center indicator; the ruler moves beneath it while the value changes.
- Numeric value shown in a directly editable field.
- Active indicator and value use a strong accent, with blue as the reference treatment.
- Optional keyframe diamond, interpolation/curve shortcut, reset, and property-specific actions.
- No generic default slider track as the primary interaction.

### Interaction requirements

- Dragging the ruler changes the value continuously.
- Support coarse and fine sensitivity.
- Use property-specific ranges, units, precision, and clamping rules.
- Support direct numeric entry and validation.
- Support snapping where meaningful.
- Support keyframe-aware editing: changing an animated property at a time with a keyframe updates that keyframe; behavior between keyframes follows the animation model.
- Clearly distinguish a static value from an animated value.
- Expose accessibility actions and a non-gesture input alternative.

### Property coverage

Position, scale, width, height, rotation, opacity, blur, glow, audio level, and effect parameters may use the ruler where the unit/range is appropriate. Some properties may require a dial, color control, curve editor, or other specialized input instead.

## 8. Expandable timeline

Three modes:

1. Compact: minimal tracks for preview-focused work.
2. Expanded: default editing view with multiple tracks and keyframes.
3. Full-screen: dedicated timeline editing with more visible layers and detailed controls.

Requirements:
- Adjustable height with a clear drag handle.
- Horizontal scroll and pinch-to-zoom on the time ruler.
- Stable playhead and accurate time/frame display.
- Layer visibility, lock, mute/solo where applicable.
- Layer reorder, grouping, duplicate, delete, and rename.
- Keyframe selection, move, copy, paste, and delete.
- Snapping to playhead, markers, clips, and keyframes.
- Adjustable track heights.
- Audio waveform and clip visualization where supported.
- Markers and work-area range.
- Safe handling of large projects and many layers.
- The root/primary visual layer is the first row and has a restrained accent distinction. Additional visual layers follow beneath it; audio tracks are grouped at the bottom.
- Every clip uses frame-derived duration for its timebar width, visible leading/trailing trim handles, and keyframe diamonds positioned at their actual composition-frame locations on the layer row.
- An AE-style cache strip sits directly beneath the ruler. Green denotes an in-memory frame; blue denotes a disk-cached frame. Cache coverage is gathered asynchronously and never performs directory scans from the view body.
- The ruler, cache strip, markers, lanes and playhead share one TimelineCoordinateSpace created from a single parent measurement. The playhead remains center-locked while content scrolls beneath it.
- Clip-body dragging moves a clip; the leading and trailing handles trim source/destination ranges through the frame-based timeline engine. These gestures must remain distinct from horizontal timeline scrubbing and vertical lane scrolling.

Timeline timebase must be deterministic. Frame/time conversions and rounding behavior must be documented in the architecture and tested. The current mobile playhead model is center-locked/content-scrolls, not the desktop moving-playhead model.

## 9. Keyframe and graph editor

Required workflows:
- Add, select, move, duplicate, and delete keyframes.
- Copy/paste keyframes and supported property values.
- Temporal interpolation controls.
- Spatial interpolation where meaningful.
- Value graph and velocity graph.
- Editable Bezier handles.
- Ease presets such as Linear, Ease In, Ease Out, and Ease In Out.
- Per-property graph selection and clear active-property indication.

The UI must not imply a graph mode or interpolation type is supported by the runtime until it is implemented and tested.

## 10. Effects Studio

Three distinct surfaces:

### Effect Browser
- Search and category browsing.
- Categories such as blur, color, distortion, glow, time, procedural, stylize, and transform.
- Installed effects, favorites, and presets.
- Effect compatibility and requirements.

### Effect Stack
- Ordered list of applied effects.
- Reorder, enable/disable, duplicate, remove, and open inspector.
- Clear indication of unsupported or unavailable effects.
- Preserve stack order and parameter state in the project.

### Effect Inspector
- Typed controls for effect parameters.
- Precision ruler controls when appropriate.
- Keyframe and interpolation access for animatable parameters.
- Reset and default values.
- Advanced parameters and diagnostics when useful.

Imported FFX presets must be mapped through a conversion layer. A parsed preset is not automatically a renderable effect.

## 11. Other workspaces

- Media browser and asset management.
- Text studio and typography.
- Shape and path editing.
- Masking and feathering.
- Audio editing and mixing.
- Camera and spatial composition controls.
- Precompositions/nested compositions.
- Expression editor, subject to sandboxing and explicit support.
- Preset manager.
- Project settings and composition settings.
- Recovery and autosave.
- Export queue and export history.
- Account, subscription, storage, and notifications if the product requires them.

## 12. Export experience

The current Render sheet provides H.264 MP4 output with Original, 480p, 720p, 1080p, 1440p and 2160p resolution presets, frame-rate selection and bitrate quality presets. It displays available storage, an approximate output-size estimate, elapsed time and a progress-derived remaining-time estimate. Scheduled timeline audio is mixed and muxed when present.

The Render Queue persists jobs across app launches and exposes queued/rendering/done/failed/cancelled states, reordering, pause-after-current, cancellation, retry and completed-output sharing. It requeues interrupted jobs after removing partial output; it does not promise background rendering while the app is suspended or terminated. Do not expose hardware/software encoder selection or other controls until the active AVFoundation path supports and validates them.

## 13. Settings

Organize settings into:
- Interface and accessibility.
- Editor gestures and timeline.
- Performance and preview quality.
- Project defaults.
- Storage, cache, and recovery.
- Export defaults.
- Audio.
- Account and security.
- Notifications.
- About, diagnostics, and version information.

Only the Format and Preview tabs are currently exposed in Project Settings. Editing and import controls remain hidden until each setting is connected to a working engine path; inactive controls must not imply functionality.

### Performance and cache visibility

The Performance settings surface reports current process memory headroom, preview-frame cache RAM, decoded-frame cache RAM, pooled Metal texture bytes and their combined occupancy. It exposes separate **Purge Preview Cache** and **Purge All Caches** actions. Preview purge releases in-memory preview/decoder/GPU resources while retaining disk cache data; all-cache purge additionally removes disposable disk caches. Neither action removes projects or imported source media.

## 14. Accessibility and responsive behavior

- Respect safe areas and system navigation.
- Support portrait and landscape where the platform allows.
- Ensure controls have accessible labels and state announcements.
- Provide alternatives to complex gestures.
- Support larger text without clipping essential controls.
- Maintain sufficient touch target sizes.
- Avoid relying on color alone to communicate selection or errors.
- Handle keyboard, pointer, and external input when supported.

## 15. Design acceptance criteria

The main editor design is ready for implementation when:
- The layout is specified at representative phone sizes and orientations.
- Layer tap, sheet expansion, sheet dismissal, and dock transitions are defined.
- Transform compact and dedicated modes are fully specified.
- Trackpad gestures and coordinate mapping are documented.
- Precision ruler behavior, units, ranges, and numeric entry are specified.
- Timeline resize, zoom, scroll, selection, and keyframe gestures are defined.
- Gesture conflicts and accessibility alternatives are addressed.
- All controls map to a defined application capability or are explicitly marked as future work.


## 17. Effects panel and comparison preview

The Effects panel splits one source image vertically at 50% above both the effect stack and selected-effect controls: Original on the left and Effect on the right. Its image source is persisted per project and can be Current Frame, Project Thumbnail or Aether Default, which uses the bundled generated studio still-life test image. Current Frame observes the live composition frame store; Project Thumbnail uses the media-derived project thumbnail service.

All effect controls are live. Custom ruler sliders snap to declared parameter steps, publish values during drag changes and emit a selection haptic when crossing a step. Custom toggles are used for effect enablement and boolean typed parameters. Typed colour parameters use a hue/saturation wheel. Color Balance groups use dedicated Shadows, Midtones and Highlights wheels while preserving the underlying RGB adjustment parameters. ABI v2 path parameters use an interactive curve graph with draggable points, reset, add and remove actions.

The effect stack uses flat dark rows, thin separators, clear ON/OFF states and an explicit Reorder/Done mode that exposes drag handles. The panel preview work is serialized and coalesced so rapid control changes replace stale pending renders instead of queuing an unbounded number of GPU jobs.

Failure isolation is mandatory. Each invalid package is logged and skipped without blocking healthy package discovery. Duplicate package identifiers are detected before dictionary construction. Runtime package execution retries failed batches individually and skips only the effect that fails.

## 16. Shared property-panel shell

All selected-layer property surfaces use the shared `AetherPropertyPanel` layout: persistent numeric readouts across the top, a utility rail on the left, the active gesture/graph surface in the center, and vertical mode tabs on the right. The right rail changes the active mode only. The left rail holds property keyframe toggles, reset, anchor access, and panel utilities.

Rulers keep the center pointer fixed while the tick scale scrolls underneath. The 2D transform trackpad and paired rulers publish bound values during `.onChanged`; drag end is reserved for keyframe insertion/finalization. Graph keyframe and easing-handle drags also publish live preview updates.

Panel mode inventory:
- Transform: Move, Rotate, Scale, Skew; Anchor Point is a left-rail utility. Skew is disabled until the underlying transform model supports persistent skew values.
- Appearance: Border, Shadow, Blend. Blend mode and opacity are in the shared panel. Filter/Adjust modes are not currently represented by the existing appearance model.
- Shape: Geometry, Fill, Stroke, Trim.
- Text: Text, Style, Animate.
- Graph: Value, Speed.

The selected-layer action grid uses five columns across three rows, flat dark cells, hairline separators, and no card shadow. Accent is reserved for active states.

Colour selection currently uses the platform colour picker and HEX entry. A dedicated HSL/RGB ruler set, eyedropper, and saved palette are not implemented and remain open design work. These panels replace the bottom contextual dock in place. The panel surface is full-width, edge-to-edge and uses no system sheet chrome.


## Graph Editor reference-driven interaction

The graph workspace has two distinct modes in addition to the Value Graph:
- **Speed Graph (After Effects workflow):** property velocity versus composition time, with a visible zero baseline, current-time indicator, draggable speed handles, horizontal influence drag, zoom and fit controls. Scalar properties use signed velocity. Position uses spatial speed magnitude.
- **Curve Editor (Alight Motion workflow):** one normalized easing curve per adjacent keyframe interval. The playhead chooses the active interval. The square plot uses original interval time on X and remapped progress on Y. Two handles are directly draggable; the right rail contains compact easing presets; the footer shows the active cubic-bezier parameters and interval navigation.
- Curve overshoot is an explicit mode. Y control points may leave 0–1 only while enabled; time control points remain ordered and monotonic so frame-to-progress evaluation remains deterministic.
- Curve copy/paste targets the selected interval. Paste to All applies to outgoing intervals of the selected property only and never mutates another property or layer.
- Keep Aether's dark surfaces, compact typography, restrained accent, accessible hit targets, and adaptive phone/tablet layout. Do not reproduce reference-app logos or proprietary artwork.


## 18. Full timeline redesign

The timeline is one synchronized editing workspace, not independently positioned subviews. Compact, expanded and full-screen modes remain supported. The preview stays docked above the timeline and the bottom contextual dock remains the primary mobile tool switcher.

### Shared time and viewport contract
- The playhead frame is the sole time source. Playback state owns it while playing; paused editor state owns it otherwise. Every timeline view consumes the same resolved frame.
- Each rendered frame constructs one immutable viewport containing lane width, points-per-second, zoom, frame rate, playhead frame and content offset. Ruler, lanes, cache strip, markers, keyframes and graph time axis receive that viewport.
- Horizontal panning preserves the center-locked playhead/content-scrolls model. Zoom changes only the shared viewport scale.
- Scrubbing coalesces touch updates and uses the existing interactive decoder session/ring buffer; it must not construct a decoder or issue an expensive seek for each drag delta.

### Timeline hierarchy and rows
- The composition/root track is visually distinguished at the top. Visual layers follow in render-order-consistent rows; audio tracks are grouped below visual layers.
- Rows show a compact source icon, truncated name, colored duration bar, in/out trim handles and keyframe diamonds positioned through the shared viewport.
- Green denotes memory-resident frames and blue denotes disk-resident frames. The cache strip is optional in settings and updates only affected ranges.

### Switches and modes
- A mobile-collapsed switches column exposes Video/Solo, Lock and Shy. Shy hides a layer from the timeline list only and never suppresses rendering.
- A visible tap control toggles Switches/Modes globally or per row. Modes exposes blend mode and track matte.
- Switch painting begins only on a switch control and must yield to vertical scrolling.
- Solo and Shy are persisted per TimelineLayer. Existing visibility and lock state remain backward-compatible and persisted.

### Keyframe navigator and interpolation
- Each animatable property shows a filled diamond at an exact keyframe, an empty state between keys, and previous/next navigation.
- Hold is a true outgoing interpolation mode: the value remains constant until the next keyframe.
- Rove Across Time redistributes roving keys between fixed endpoints using spatial arc length for spatial tracks and value distance for scalar tracks.
- Keyframe labels use a persisted named color palette; color is not the sole selection indicator.

### Graph workspace
- Graph mode replaces layer bars in the same timeline workspace, not a detached modal sheet.
- Position defaults to Speed Graph; Opacity and effect parameters default to Value Graph. Explicit user selection overrides defaults.
- Multiple selected properties display simultaneously with stable distinct colors and labels.
- Bezier handles use the existing per-keyframe speed/influence evaluator. Snapping covers keyframe times/values, playhead, clip boundaries, markers and composition/work-area bounds with visible guides.
- Easy Ease applies a documented default temporal ease to selected keys without discarding unrelated metadata.

### Transform workspace and mobile adaptations
- Transform controls mutate project state continuously during gestures; drag end groups history rather than applying a staged draft.
- Composition-space bounds, corner, rotation and anchor handles use compositor transform mapping.
- Expanded Transform includes a 2D precision trackpad and per-property keyframe navigation.
- There are no required keyboard shortcuts. Switches/Modes, Position and Parent visibility have explicit tappable controls.
- Switch-state drag begins on the switch icon only, preventing conflict with vertical scrolling.
- Desktop AE keyboard shortcuts and hover-only affordances are intentionally replaced by explicit mobile controls and touch targets.
