# Architecture

Aether uses a modular, feature-oriented architecture. The XcodeGen project target compiles the app sources while folder boundaries enforce responsibility boundaries; future subsystems may become local Swift packages when independent compilation and dependency isolation provide concrete value.

## Layers

- **App** composes the application and injects shared state.
- **Core/Models** contains Codable domain types with no SwiftUI dependencies.
- **Core/Storage** owns project serialization and app-managed asset paths.
- **Core/Media** owns import, inspection, metadata and thumbnail services.
- **Core/Rendering** owns composition and renderer contracts, independent of view code.
- **Features** owns project library, editor, timeline, effects and export presentation.
- **Tests** verifies domain invariants and service behavior.

## Data ownership
Each project has a stable UUID and a JSON manifest in Application Support. Imported assets are copied into the project's managed Media directory. Original user files are not modified. Project manifest writes are atomic.

## Rendering boundary
Views must not directly implement media decoding, frame scheduling, effect execution or export. Those responsibilities belong behind Core service protocols and are introduced incrementally.
