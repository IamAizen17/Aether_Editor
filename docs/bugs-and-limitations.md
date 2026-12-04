# Bugs and limitations

## Project files
- .aetherpjf export/import is encrypted with a password-derived AES-GCM key. Users must retain the password; there is no password recovery.
- Media bundling is optional. The current package serializes the payload in memory, so very large media packages may be constrained by device memory and the package size limit.
- After Effects .aep parsing is not implemented.
- Package import copies bundled media into project-owned storage and rejects unsafe relative paths.

## Composition and rendering
- The compositor supports initial image/video frame decoding, transforms, keyframe evaluation, nested precompositions, mattes, per-layer effects, text, shapes and adjustment effects. Multi-track audio is synchronized through AVMutableComposition/AVAudioMix; composition-level multi-track video preview is still not connected to the live playback clock.
- Waveform generation, audio extraction UI, beat detection and export audio muxing are not implemented. Multi-track preview audio mixing is implemented.
- Null layers do not yet drive parent transforms. Empty groups do not yet expose full child-management operations. Camera layers are structural placeholders, not 3D cameras.
- Adjustment layers currently apply the implemented effect stack to lower composited tracks; advanced blend modes and masks remain incomplete.
- The first radial effect is implemented with Core Image CIZoomBlur on a Metal-backed context. It is a zoom-style radial blur approximation, not a custom shader implementation.

## Text, vector and effects
- Text supports basic content and persisted size, colour, bold/italic, alignment, tracking and shadow controls. Font-family selection, text runs, advanced shaping and text animation are pending.
- Vector drawing supports point capture from the preview canvas and trackpad. SVG import is limited to basic coordinate/path data; complete SVG path commands, styles and groups are pending.
- Layered PSD parsing is not implemented yet. The PSD import entry currently reports that limitation rather than flattening or silently discarding layers.
- Auto Caption is a disabled entry until a Whisper model/runtime and caption alignment pipeline are integrated.

## Cache and diagnostics
- Idle frame prefetch and precomposition disk caching are bounded and pruned around the active frame. Cache data is disposable and cleared when a project closes or the app backgrounds/closes.
- CPU/GPU tests use the shared effect-rendering path. The memory test is a bounded allocation/headroom check, not a destructive stress test or certified benchmark.
- Preview-quality recommendations are estimates based on device RAM and Metal working-set budget. They still require physical-device validation.

## Release readiness
- Physical iPhone/iPad layout, memory, playback and export validation remains outstanding.
- The manual IPA workflow produces an unsigned archive. Apple signing and provisioning are required for TestFlight.


## Rendering foundation
- The Phase 1 render graph currently handles the existing built-in Core Image effect stack. The full composition compositor still uses its existing UIKit/Core Image layer assembly path; playback and export do not yet share a unified render graph.
- Metal shader compilation, compute-pipeline creation, dispatch and bounded texture reuse are available as low-level services. Shader ABI v1 is defined and validated, including its texture, colour, coordinate and parameter-buffer contract. The package runtime now includes an explicit RGBA16Float texture bridge and ordered render-graph package nodes. Per-layer and adjustment-layer package effects execute through graph nodes, while full layer assembly remains on the existing UIKit/Core Image compositor. The current bundled-effect batch is awaiting Simulator verification.
- Render scheduling, cancellation, frame-cache integration and full composition-renderer migration remain incomplete. The rendering foundation passed Simulator build and tests in workflow run `47364548084`; the later task-ledger-only commit is awaiting its own Simulator workflow.

- Render request tokens suppress stale compositor results and cancel outstanding AVAssetImageGenerator requests when a newer frame request starts. Precomposition cache keys now include output-size variant, colour-space contract, composition revision and a stable digest of built-in/package effect parameters. Media-source decode cache keys remain source-frame based because decoded source frames are resolution-independent only within their configured generator size.

- The composition clock is connected to a CADisplayLink-driven workspace playhead and preview prefetch. Video composition rendering remains asynchronous and cache-backed; selected-source AVPlayer is used for video decoding while a dedicated AVMutableComposition/AVAudioMix player handles synchronized multi-track audio. Full multi-track video preview remains open.

- Package effects are now part of the persistent timeline layer model and execute in the composition compositor. The effects panel now exposes bundled and installed package browsing with manifest-driven parameter controls. Package preview thumbnails and one unified interleaved effect stack remain open.

- Audio layer settings, deterministic audio scheduling and AVMutableComposition/AVAudioMix playback are connected. The selected-source AVPlayer remains the video decode fallback; synchronized multi-track visual playback and export remain open.

- The audio segment scheduler, persisted layer audio settings and AVMutableComposition/AVAudioMix builder are connected to a dedicated workspace AVPlayer and composition clock. App background and AVAudioSession interruption/route-change handling are implemented; export audio muxing remains open.

- Audio mix rebuilding is intentionally skipped for visual-only edits by comparing a deterministic audio schedule signature; media replacement or audio schedule changes rebuild the mix.

- AVMutableComposition/AVAudioMix has a generated-CAF integration test, but sustained audio synchronization and sample-rate behavior still require device validation.


## Modular effects
- Bundled `.aethereffect` directories are copied into the app and test bundles, discovered automatically and compiled from Metal source at runtime. The first bundled Soft Glow package validates this path. Metal compilation is not a build-time `metallib` step; each package compiles into an isolated library on first load.
- The new Effect Library is manifest-driven for package effects. Existing `TimelineEffectKind` values and their Core Image rendering switch remain as a backward-compatibility path for projects and saved stacks created before the package migration. Full conversion to one unified interleaved stack and removal of legacy effect cases remain open.
- Third-party packages are executable shader input. Package validation constrains paths, size, metadata, parameter values and ABI, but does not sandbox arbitrary Metal code; package signing/trust and user-facing publisher provenance remain open.


## Timeline retiming
- Video frame scheduling supports forward, reverse and held-frame clips. Source-duration-aware trim-out clamping is not yet persisted, so reverse mapping can only enforce the lower source-frame boundary until media duration is incorporated into the scheduler.
- The audio scheduler intentionally omits reversed and held clips. Reverse audio, pitch-preserving time stretch and explicit hold-audio behavior are not implemented.

- Composition preview now applies transient selected-layer hide/solo filtering, deterministic track order and evaluated opacity. Blend modes, adjustment-layer solo semantics and persistent solo state are not implemented.

- Blend modes are persisted and rendered for eight initial modes. Adjustment-layer blend modes and advanced colour blend models remain open.
- Solo/hide preview state is transient and not persisted. Soloing an adjustment layer does not yet include the lower-track source stack it modifies.

- Blend modes are persisted and rendered for eight initial modes. Adjustment-layer blend modes and advanced colour blend models remain open.
- Solo/hide preview state is transient and not persisted. Soloing an adjustment layer does not yet include the lower-track source stack it modifies.

- Measured source duration is persisted on timeline clips and used to clamp source lookup, trim/split operations and forward audio segments. Reverse/hold audio remains omitted until a defined reverse-audio and time-stretch implementation exists.

- The composition preview can hold the nearest earlier cached frame for up to six frames when rendering falls behind. This is a visual fallback, not real-time delivery; sustained playback smoothness still requires physical-device profiling.


## Export
- Composition export now muxes the scheduled direct-layer audio mix into the H.264 MP4 through an intermediate mixed M4A. Audio inside nested precompositions is still not flattened into the parent audio schedule.
- Export currently renders frames sequentially and has not been profiled on physical devices. Full-resolution 4K memory pressure, background export lifecycle and Photos save/share UI remain open.

- Export controls, MP4 sharing/Photos save and direct-composition audio muxing are connected. Background export execution and device-level performance validation remain open.

- Package parameter keyframes are now evaluated by the render path and exposed as timeline markers. Dragging effect keyframes directly in the timeline and keyframe interpolation editing remain follow-up work.


- Auto preview quality uses conservative device-memory and thermal-state dimensions; this is a heuristic, not a measured guarantee of real-time playback on every iPhone.
- The preview frame cache and prefetch path are connected. Auto resolution adapts to measured frame render cost, but prefetch remains forward-oriented and does not yet adapt its look-ahead window. Physical iPhone 11 frame pacing, sustained thermal load and memory use still require device validation.
- The new .aetherpjf v2 format is reversible encoding, not encryption. Anyone who can inspect the app can reverse the encoding and read the project. SHA-256 detects accidental corruption but is not an authenticity or anti-tampering signature.
- Legacy v1 project files still require their original password during import. New project exports do not use passwords.
- Imported custom fonts are registered for the current app process and metadata persists across launches. Font collections currently select the first font descriptor in the collection; per-face selection and font removal UI remain open.
- Audio extraction, nested precomposition audio flattening and MP4 audio muxing are connected. Reverse-audio playback, pitch-preserving time stretch and sustained device playback validation remain open.
- Shape picker exposes 22 primitives. Polygon/path editing handles, Bézier controls and per-vertex editing remain open.

- Timeline layer stacking is now consistent between the UI and compositor: higher track indices are shown first and composited last. Existing projects retain their stored track indices; no automatic destructive renumbering is performed.
- PhotosPicker image and video imports preserve the original provider filename in app-managed project media storage. Some providers may still supply a generic filename; the importer preserves the name it receives.
- Custom font files are registered during app startup and again when the font library is opened. Font removal and per-face selection for TTC collections remain open.

- Audio waveforms are peak envelopes, not full-resolution sample displays. Beat/transient detection, waveform zoom levels and marker generation are not implemented yet.
- Waveforms currently render for separate audio media layers. Video-layer source audio does not show a waveform until extracted to a dedicated audio layer.
