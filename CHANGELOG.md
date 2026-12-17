# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [1.1.0] - 2026-12-17

### Added
- Interface languages: English (default), Lithuanian and Russian, switchable live from the **Language** menu.
- Localization tests: every string exists in every language and format specifiers match.
- MIT license, contributing guide, security policy and issue templates.
- `CLICKGUARD_OPEN=test,exclusions` and `CLICKGUARD_SNAPSHOT_DIR` environment variables that open windows at launch and save PNGs of them (see docs/TESTING.md).

### Changed
- The app is built as a universal binary (Apple Silicon and Intel).
- Bundle identifier is now `io.github.dixinode.ClickGuard`. Settings, Accessibility access and the login item have to be set up again once.
- Documentation and code comments are in English.
- CI runs on pushes to `main`, on pull requests and on demand.

## 1.0.1 - 2026-12-16

### Fixed
- When macOS disables the event tap (timeout or user input), it is re-enabled; after three disables within a minute the filter stops and offers “Resume filter”.
- Relaunch waits for the old process to exit, so the new copy no longer quits on start.
- The A/B switch remembers the last enabled mode across launches.
- “Open at login” is no longer labelled unavailable before the first registration.

### Added
- GitHub Actions build that uploads the ad hoc signed app.

## 1.0.0 - 2026-12-16

### Added
- First release: menu bar app with the drag filter, tolerance radius 1–15 pt, pause, excluded apps, open at login, “Test a click” window, unit tests and build scripts.

[1.1.0]: https://github.com/dixinode/ClickGuard/releases/tag/v1.1.0
