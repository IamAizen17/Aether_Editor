# Testing

## Automated validation

The GitHub Actions Test Run workflow:
- Validates required repository files and the XcodeGen specification.
- Validates workflow YAML.
- Generates the Xcode project on a macOS runner.
- Builds and tests the iOS app on an available iPhone Simulator with code signing disabled.

## Current test coverage

- Project model defaults and blank-name fallback.
- Versioned project manifest writes.
- Migration from the legacy unwrapped project manifest format.
- Quarantine of unreadable manifests without blocking valid projects.
- Rejection of media paths that escape the project directory.
- Media import copy behavior and project-relative asset paths.

Latest verified run: 7 tests passed, 0 failures.

## Manual validation still required

- iPhone X / iOS 16 layout and interaction review.
- Current iPhone hardware and iOS version playback review.
- iPad portrait and landscape layout review.
- Large media import and memory-pressure testing.
