# Bugs and limitations

- The current timeline is an asset-selection and preview surface, not yet a nonlinear editing timeline. Clip timing, multiple editable tracks, trimming, splitting, keyframes and snapping are not implemented.
- Imported media is copied into app-owned project storage. Import progress, cancellation, duplicate detection and background transfer are not implemented.
- Image preview and basic AVPlayer-backed video/audio playback are implemented. Metadata extraction, thumbnails, waveform generation, preview caching and media relinking are not implemented.
- Playback timecode follows the source player's current time and the project's configured frame rate; it is not yet synchronized to an editable composition timebase.
- Project schema versioning, migration, malformed-project recovery, project deletion and autosave recovery remain outstanding.
- Undo/redo and most contextual tools are visibly disabled or are selection-only until their editing commands exist.
- The unsigned IPA workflow does not produce an installable or TestFlight-ready signed build.
- Physical-device layout and playback validation on iPhone and iPad is still required.
- GitHub Actions specification validation has passed. The simulator build/test for the latest UI changes is still pending.
