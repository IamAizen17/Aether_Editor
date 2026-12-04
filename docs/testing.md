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

Latest baseline Simulator run executed 114 tests and exposed 10 assertion failures. The eight nested-audio failures were caused by a fixture UUID mismatch; the two matte-precomposition failures exposed an implementation regression. Both defects have been patched. The Simulator workflow triggered by the regression-fix commit and the subsequent import/persistence commits must complete successfully before this batch is considered verified.

## Manual validation still required

- iPhone X / iOS 16 layout and interaction review.
- Current iPhone hardware and iOS version playback review.
- iPad portrait and landscape layout review.
- Large media import and memory-pressure testing.
