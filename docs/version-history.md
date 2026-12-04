# Version history

## 0.1.0
- Initial modular SwiftUI app foundation.
- Added project model, JSON persistence and app-owned media importing.
- Added project library and starter editing workspace.
- Added XcodeGen project specification and GitHub Actions simulator/IPA workflows.

- 2026-12-04: Added the first functional editor UI, media preview/playback, versioned project manifests, legacy migration, corrupt-manifest recovery, and isolated media importing. GitHub Actions simulator build passed with 7 tests.


## 2026-12-04: Engine expansion
- Added password-encrypted .aetherpjf packages with optional media inclusion.
- Added nested project import, Elements controls, vector drawing entry points and persisted text styling.
- Added a composition compositor with adjustment-layer effects and a Metal-backed Core Image radial/zoom blur.
- Added shared CPU/GPU rendering diagnostics and bounded memory-pressure assessment.
- Fixed compile errors in timeline callback scope, optional composition IDs and precomposition cache metadata; final simulator verification is pending.


## 2026-12-04: Rendering foundation, Phase 1
- Added a shared CPU/Metal Core Image render context and ordered CIImage render graph; built-in effect rendering now uses the graph.
- Added Metal shader compilation, compute-pipeline caching, compute dispatch and a texture pool bounded by both object count and estimated allocation bytes.
- Added render graph and Metal execution tests. Simulator validation is pending; the initial CI compile error in texture-pool initialization was corrected before the latest run.
