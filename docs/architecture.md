# Architecture and Technical Decisions

## Current status

The repository's application stack and implementation architecture have not yet been verified. This document deliberately records unknowns instead of assuming a framework or platform.

## Required discovery

Before implementing application features, inspect and record:

- Languages, frameworks, SDKs, and minimum platform versions.
- App entry points and build configurations.
- Navigation and UI composition patterns.
- State management and dependency injection.
- Composition preview and rendering pipeline.
- Timeline and animation data model.
- Media import, decoding, and asset lifecycle.
- Project serialization, migrations, autosave, and recovery.
- Existing FFmpeg/compression implementation and integration boundaries.
- GPU/shader APIs and effect execution model.
- Background tasks, concurrency, and cancellation.
- Tests, CI, formatting, linting, and static analysis.
- Signing, packaging, and deployment targets.

## Proposed logical boundaries

These are architectural targets, not claims about existing code:

1. **Application shell:** navigation, lifecycle, settings, account, and workspace routing.
2. **Editor UI:** preview, dock, contextual sheet, timeline, inspectors, and gestures.
3. **Project domain:** composition, layers, tracks, media references, effects, keyframes, and project operations.
4. **Animation engine:** timebase, interpolation, keyframe evaluation, and transform math.
5. **Media pipeline:** import, metadata, decode, thumbnail, audio, and cache.
6. **Rendering engine:** composition evaluation, effect graph, GPU/CPU execution, and preview.
7. **Interchange:** FFX/AEP parsing, semantic mapping, intermediate representation, and conversion diagnostics.
8. **Export engine:** frame production, audio muxing, encoding, progress, cancellation, and recovery.
9. **Persistence:** project format, migrations, autosave, recovery, and asset management.

Keep parsing, semantic conversion, effect evaluation, preview rendering, and final export separate so each can be tested independently.

## Core domain concepts to evaluate

- Project and composition.
- Media asset and asset reference.
- Layer and track.
- Transform and anchor point.
- Property and typed value.
- Keyframe and interpolation metadata.
- Effect definition, effect instance, and effect parameters.
- Mask, shape, text, audio, and camera data.
- Work area, marker, and export profile.

Do not finalize these models until the existing codebase and project requirements have been inspected.

## Decision record

| Decision | Status | Notes |
|---|---|---|
| Bottom contextual dock | Accepted | Product UI decision |
| Layer-tap contextual bottom sheet | Accepted | Based on supplied reference |
| Compact + dedicated transform | Accepted | Both modes required |
| Expandable timeline | Accepted | Compact, expanded, full-screen |
| Precision ruler controls | Accepted | Fixed indicator and tick marks |
| App framework | Unknown | Inspect repository |
| Rendering backend | Unknown | Inspect repository and platform |
| Project file format | Unknown | Must be designed and versioned |
| Export backend | Unknown | Inspect existing compression code |
