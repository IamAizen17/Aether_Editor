# Version History

Dates use ISO 8601.

## 2026-12-04

### Native application foundation

- Added the native SwiftUI iOS/iPadOS Xcode project with iOS 16.0 deployment target.
- Added project library and project creation flow.
- Added initial Codable project and media asset models.
- Added JSON project manifest persistence in Application Support.
- Added document-picker import for video, image, and audio assets.
- Added project-owned media file storage.
- Added an initial editor workspace shell with preview placeholder, playback controls, media list, and contextual dock.
- Added a GitHub Actions iOS Simulator build workflow.
- Recorded the independent Aether implementation boundary and explicit Vanta Studio no-port decision.

### Verification status

- Repository tree and feature-branch diff inspected.
- Xcode build not run: the current execution environment does not include Xcode or an Apple SDK. GitHub Actions has been configured to perform the simulator build when a workflow run is triggered.
- No runtime/device tests have been performed.
