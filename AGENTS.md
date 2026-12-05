# Aether Editor Agent Contract

Read this file before every implementation task.

## Repository workflow
- The long-lived development branch is `test-flight`; the only project PR targets `main`.
- Keep all work on the existing branch and update the existing PR. Do not create branches or PRs unless the owner explicitly requests a restart.
- Never reset, force-push, or rewrite `main`.
- Do not merge the PR without explicit owner approval.
- Update TASK.md after meaningful work and keep documentation aligned with implementation.

## Project generation and builds
- Do not commit an `.xcodeproj` or `.xcworkspace`.
- `project.yml` is the source of truth. GitHub Actions installs XcodeGen and generates the Xcode project during CI.
- Build IPA artifacts through `.github/workflows/manual-ipa.yml`.
- Unsigned IPA artifacts are not installable until signed with an appropriate certificate and provisioning profile.
- Keep generated build products out of Git.

## Architecture
- Keep the app modular by responsibility: App, Core/Models, Core/Storage, Core/Media, Core/Rendering, Features, and Tests.
- Keep domain models and media/project services independent from SwiftUI views.
- Features own their presentation and coordinate through explicit services or state stores.
- Avoid giant view files and global mutable state.
- Keep media operations bounded, cancellable where practical, and safe for large files.
- Persist project data atomically and keep imported assets inside app-owned project storage.
- Preserve source files; do not mutate originals.

## Product constraints
- Native Swift and SwiftUI.
- iOS/iPadOS 16.0 minimum; support iPhone and iPad with adaptive layouts.
- Newer iOS visual APIs must be guarded with availability checks and have iOS 16-compatible fallbacks.
- Vanta Studio is a technical reference for media importing, file handling, storage and CI only. Do not copy Vanta source code.
- Do not port Vanta's compressor, compression UI, or encoding engine.
- Aether must have its own editor, timeline, composition, rendering and effects architecture.
- Use an original professional dark interface with a restrained green accent.

## Engineering standards
- Inspect relevant code and docs before editing.
- Preserve existing user work and unrelated behavior.
- Validate Swift syntax/builds/tests through GitHub Actions when local Apple tooling is unavailable.
- Do not claim a build or IPA succeeded until the corresponding workflow artifact exists.
- Report exact checks and remaining limitations.
