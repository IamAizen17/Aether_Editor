# Bugs and limitations

- The current timeline is an asset-selection and preview surface, not yet a nonlinear editing timeline. Clip timing, multiple editable tracks, trimming, splitting, keyframes and snapping are not implemented.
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
