# Bugs and limitations

- The redesigned timeline currently displays imported media as selectable layer rows. It is not yet a nonlinear editing timeline: clip start/end times, multiple independently editable clips per layer, drag placement, trimming, splitting, keyframes, playhead scrubbing and snapping are not implemented.
- The editor now has a four-tab project settings sheet. Format values and preview/editing preferences persist per project, but preview quality and motion-blur controls are not yet connected to a render engine, and editing toggles are not yet connected to clip commands.
- Beat markers can be added during source playback and navigated within the current editor session; they are not persisted or backed by audio beat detection.
- Undo/redo, layer duplication/copy/paste, preset saving, shape/text creation, vector/drawing tools, and final video export remain unavailable. The UI reports unavailable operations instead of simulating success.
- Composition duration is currently a project setting, not yet derived from the end time of the furthest timeline clip.
- Project manifests use schema version 1. Legacy manifests migrate on load; unreadable manifests are quarantined in Recovery. Future schema versions are preserved but skipped.
- Imported media is copied into app-owned project storage. Security-scoped access, partial-failure reporting and rollback on manifest-save failure are implemented.
- Import progress, cancellation, duplicate detection, metadata extraction, thumbnails, waveform generation, preview caching and media relinking are not implemented.
- Project composition settings now persist aspect dimensions, frame rate and background color. Existing project files decode with safe defaults for the newly added background property.
- The project library supports project creation, rename, duplicate, delete, sorting, search, and manifest-only .aetherpjf export/import. Media files are not bundled in .aetherpjf yet.
- After Effects .aep and generic XML project import are not implemented. The importer reports unsupported formats rather than pretending to parse them.
- Project cards currently use generated composition thumbnails; media-derived thumbnail generation is still pending.
- App language preference is selectable, but full translated string catalogs have not been added yet.
- The stress test is a short CPU workload and responsiveness check, not a device performance certification or thermal benchmark.
- Image preview and basic AVPlayer-backed video/audio playback are implemented. Playback timecode follows source playback time rather than an editable composition timebase.
- Undo/redo and most contextual tools remain disabled or selection-only until their editing commands exist.
- The manual IPA workflow packages an unsigned archive. It is not an installable or TestFlight-ready signed build.
- Physical-device layout and playback validation on iPhone and iPad remains outstanding.
