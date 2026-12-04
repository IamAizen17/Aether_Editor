# Bugs and limitations

## Menu and project library
- Project opening and project selection are separate actions. Multi-select deletion requires explicit confirmation.
- Aether .aetherpjf import currently contains the project manifest only; imported media is not bundled.
- After Effects .aep import is not implemented. The UI identifies it as planned rather than supported.
- Project cards currently use generated composition thumbnails; media-derived thumbnails are pending.
- Home recent-project labels update on a minute cadence and show "just now" for projects modified less than one minute ago.

## Settings and diagnostics
- Device information is displayed locally and is not automatically uploaded.
- CPU and Metal GPU diagnostics are lightweight local workloads, not certified performance, thermal or stability benchmarks.
- The Donate tab is present, but an official donation URL has not been configured.
- The project is proprietary; no open-source license is granted by the repository link.

## Editor and engine
- Timeline rows currently represent imported media as selectable layer rows, not independently timed clips.
- Clip placement, trimming, splitting, moving, reordering, scrubbing, keyframes, snapping and ripple editing are not implemented.
- Beat markers are manually created and session-only; audio beat detection and persistence are not implemented.
- Preview quality and motion-blur values are stored but not connected to a renderer.
- Undo/redo, layer duplication/copy/paste, preset saving, shape/text creation and final video export remain unavailable.
- Composition duration is a project setting, not yet derived from clip end times.
- Import progress, cancellation, duplicate detection, metadata extraction, thumbnails, waveform generation, preview caching and media relinking are pending.
- Physical-device layout and playback validation on iPhone and iPad remains outstanding.
- The manual IPA workflow packages an unsigned archive. It is not an installable or TestFlight-ready signed build.
