# Aether Animation Graph and Keyframe Parity

## Product direction

Aether uses one versioned animation model and one deterministic evaluator across transforms, effect parameters, audio automation, time remapping, masks, and shape/text animation. The UI may expose different graph editors, but it must not implement separate interpolation math.

## After Effects behavior to preserve

- Value Graph: property value versus composition time.
- Speed Graph: signed derivative of property value with respect to time.
- Temporal interpolation is independent from spatial interpolation.
- Temporal modes: Hold, Linear, Bezier, Continuous Bezier, and Auto Bezier.
- Spatial modes: Linear, Bezier, Continuous Bezier, and Auto Bezier, with editable motion-path tangents.
- Bezier direction handles control speed and influence. Handles may be linked or split.
- Roving spatial keyframes redistribute time between fixed temporal anchors.
- Keyframe Velocity exposes incoming/outgoing speed and influence numerically.

## Alight Motion behavior to preserve

- Each adjacent keyframe pair owns an independent easing curve.
- The curve X axis is normalized original time in that interval; Y is normalized remapped progress.
- Cubic Bezier handles are directly draggable.
- Presets, overshoot, copy curve, paste curve, and paste curve to all keyframe intervals are supported.
- The curve editor is contextual to the selected property and interval.

## Aether architecture

1. TimelineKeyframe persists frame, value vector, per-dimension incoming/outgoing speed and influence, spatial tangents, roving state, and compatibility data.
2. TimelineGraphEngine owns interpolation, Bezier time solving, value evaluation, spatial tangent handling, roving reflow, and adaptive sampling.
3. Transform, effect, audio, and time-remap consumers call the same evaluator. No view owns animation math.
4. Graph UI is an editor for the model, not an alternate animation runtime.
5. Cache identity includes all animation data that can affect rendered output.

## Current implementation status

- Existing model has per-dimension temporal handles, spatial tangents, roving, custom Bezier evaluation, preset easing, and legacy decoding.
- Graph Editor exposes Value, Speed, and normalized Curve modes, plus multi-keyframe selection, group move/scale-by-offset, copy/paste, and delete operations. Speed mode exposes editable incoming/outgoing velocity handles and uses the exact cubic derivative for custom Bezier tracks.
- Curve mode edits one adjacent keyframe interval in normalized time/progress space, matching Alight Motion's interval easing model, with optional overshoot, direct cubic handles, a square plot, a right-side preset grid and a cubic-bezier footer. This layout follows the supplied IMG_6315 reference.
- Speed mode uses a full-width velocity plot and editable temporal handles, following the supplied IMG_6314 reference.
- A numeric Keyframe Velocity editor exposes incoming/outgoing speed and influence for the selected dimension, with finite-value and 0–100% influence validation.
- Temporal modes persist as Independent, Continuous, or Auto Bezier. Continuous mode links incoming/outgoing velocity; Auto uses monotone tangent generation to reduce overshoot.
- Spatial motion paths expose draggable keyframes and tangent handles. Linear, independent Bezier, Continuous Bezier, and Auto Bezier are supported; continuous handle drags preserve collinearity and auto tangents refresh when adjacent position keys change.
- Updating an existing keyframe changes its values without discarding its interpolation, handle, or temporal-mode metadata.
- Existing workspace auto-keyframing routes transform/effect/audio/time-remap edits into keyframe tracks.
- Time-remap and audio automation already have dedicated regression suites.
- Remaining parity work includes split/linked tangent UI refinements, multi-keyframe undo/redo, and final cross-consumer regression coverage.

## Acceptance criteria

- Value Graph and Speed Graph represent the same evaluated Bezier segment and its derivative.
- Changing a handle changes preview and export identically without moving endpoint keyframe values or times.
- Moving a multi-selection preserves relative frame/value offsets, avoids duplicate frames on a property, and refreshes temporal and spatial Auto/Continuous tangents.
- Spatial motion-path handles remain collinear in Continuous mode and auto tangents update when adjacent position keyframes change.
- Each adjacent keyframe interval can have a different easing curve.
- Copy/paste curve affects only the selected property unless Paste to All is explicitly chosen.
- Auto-keyframe edits existing animated properties at the current local frame and does not silently animate unrelated properties.
- Audio gain is sampled at fractional frame positions, not stepped once per video frame.
- Time-remap boundaries, reverse playback, split, and precompose preserve source-time mapping and keyframe rebasing.
- Cache toggles take effect immediately; purge operations release the requested cache tiers without deleting project manifests or imported media.
- iOS 16 deployment target remains supported.

## December 2026 graph reference alignment

The supplied reference set requires two distinct editing surfaces rather than a shared graph with relabelled axes:

- **Speed Graph:** signed property velocity per second on the vertical axis and composition time on the horizontal axis. The zero-velocity baseline remains visible when the plotted range crosses zero. Incoming and outgoing temporal handles edit speed and influence independently; spatial motion uses path-speed magnitude.
- **Curve Editor:** normalized interval time and remapped progress, with directly editable cubic control points. Presets remain per interval. The graph must preserve valid overshoot outside the 0–100% range when enabled and clamp only when the user explicitly disables overshoot.
- **Value Graph:** property value against composition time, retaining per-dimension editing and temporal handle controls.
- The three views share TimelineGraphEngine evaluation and serialized keyframe metadata. UI changes must not introduce a second interpolation implementation.

Recent fixes:
- The Curve Editor toolbar now exposes the overshoot command while Curve mode is active.
- Curve mode hides keyframe-selection and velocity commands that are not valid in that interaction model.
- Added regression coverage for custom Bezier value overshoot and signed negative velocity.
- Corrected TimelineLayer initializer argument ordering in split/precompose regression fixtures.
- Numeric velocity editing retains Continuous mode only when both incoming/outgoing speed and influence remain equal; changing either handle independently switches the keyframe to Independent Bezier.
