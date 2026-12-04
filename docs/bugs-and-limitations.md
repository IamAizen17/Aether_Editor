# Bugs and limitations

- The current timeline is an asset-selection and preview surface, not yet a nonlinear editing timeline. Clip timing, multiple editable tracks, trimming, splitting, keyframes and snapping are not implemented.
- Project manifests now use schema version 1. Legacy unwrapped project files migrate on load; unreadable manifests are quarantined in the Recovery directory. Future schema versions are preserved but skipped by this app version.
- Imported media is copied into app-owned project storage through Core/Media/MediaImporter. Security-scoped access, partial-failure reporting and rollback on manifest-save failure are implemented.
- Import progress, cancellation, duplicate detection and background transfer are not implemented.
- Image preview and basic AVPlayer-backed video/audio playback are implemented. Metadata extraction, thumbnails, waveform generation, preview caching and media relinking are not implemented.
- Playback timecode follows the source player's current time and the project's configured frame rate; it is not yet synchronized to an editable composition timebase.
- Project deletion, autosave recovery and asset relinking remain outstanding.
- Undo/redo and most contextual tools are visibly disabled or are selection-only until their editing commands exist.
- The unsigned IPA workflow does not produce an installable or TestFlight-ready signed build.
- Physical-device layout and playback validation on iPhone and iPad is still required.
- GitHub Actions simulator build and all 7 current unit tests passed on the latest verified implementation commit.
