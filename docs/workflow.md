# Development Workflow

## 1. Start of session

1. Read `AGENT.md`.
2. Read the active section of `TASK.md`.
3. Read relevant design, architecture, research, and bug notes.
4. Inspect the current branch, working tree, recent commits, and project files.
5. Confirm the active task and its acceptance criteria.

## 2. Before implementation

- Locate the actual implementation and all relevant call sites.
- Inspect dependencies and platform constraints.
- Identify existing behavior that must remain compatible.
- Write a short implementation plan for non-trivial changes.
- Add or update task entries and identify required tests.
- Ask for clarification only when a missing decision materially blocks safe progress.

## 3. During implementation

- Make small, coherent changes.
- Follow established project conventions.
- Preserve user changes and unrelated work.
- Add tests alongside behavior.
- Avoid placeholder code and speculative dependencies.
- Update task status as work progresses.
- Record discoveries that affect architecture or product decisions.

## 4. Validation

Run the checks supported by the actual repository, in this order where applicable:

1. Focused unit tests.
2. Parser/serialization fixtures and regression tests.
3. UI or integration tests.
4. Formatter and linter.
5. Type checker or static analysis.
6. Application build.
7. Broader test suite.
8. Device/runtime checks for touch, rendering, memory, and export.

Record exact commands and outcomes. Do not list a check as passed if it was not run.

## 5. Review and handoff

- Inspect the full diff.
- Confirm no secrets, generated artifacts, or unrelated changes were included.
- Verify documentation matches implementation.
- Update `TASK.md` and `docs/version-history.md` where appropriate.
- Record remaining risks and the next concrete action.
- Provide a concise completion report with files, checks, and limitations.

## Branch and pull request policy

Use the branch authorized by the user or the repository's established workflow. Do not switch branches, merge, force-push, delete branches, or rewrite history without authorization. Keep pull requests focused and include purpose, implementation summary, tests, and known limitations.

## Commit conventions

Prefer descriptive messages with a conventional prefix when suitable:

- `feat:` user-facing functionality.
- `fix:` defect correction.
- `docs:` documentation.
- `test:` test coverage.
- `refactor:` behavior-preserving restructuring.
- `build:` tooling or build configuration.

Do not create a commit merely to make a task appear complete.
