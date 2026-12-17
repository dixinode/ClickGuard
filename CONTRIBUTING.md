# Contributing to ClickGuard

Thanks for helping. ClickGuard is deliberately small: one setting (the tolerance radius), no dependencies, no network access. Changes that keep it that way are the easiest to accept.

## Reporting a bug

Open an issue with:

- macOS version and Mac model;
- the mouse or trackpad, how it is connected, and its DPI if you know it;
- the app where the problem happens, and whether it also happens in Finder and in the “Test a click” window;
- the radius and mode;
- what you expected and what happened.

The “Test a click” window with **Filter diagnostics** turned on shows whether the movement happened between press and release (which ClickGuard handles) or before the press or after the release (which it cannot fix).

## Building and testing

```bash
swift test            # unit tests
scripts/build_app.sh  # tests, release build, .app packaging, signing
scripts/install.sh    # installs to ~/Applications
```

Rules for code changes:

- Keep `ClickGuardCore` free of AppKit and system permissions, and cover every behaviour change there with a unit test.
- The event tap callback must never touch the disk, network, UserDefaults, Accessibility or UI, and must never block.
- Never drop or delay mouse-down and mouse-up events, and never synthesize events.
- Every user-visible string goes through `Localization.swift`.

## Translations

All strings are in `Sources/ClickGuardCore/Localization.swift`. To add a language:

1. Add a case to `AppLanguage` with its native name.
2. Add a table with every `LKey`. Keep the format specifiers (`%d`, `%@`, `%.2f`) in the same order as in English.
3. Add the language code to `CFBundleLocalizations` in `Resources/Info.plist`.
4. Run `swift test`. `LocalizationTests` fails if a key is missing or a specifier does not match.

Use the names macOS itself uses in that language for System Settings panes (for example Accessibility, Login Items).

## Pull requests

- One topic per pull request.
- `swift test` passes and `scripts/build_app.sh` builds without warnings.
- Update `README.md` and `CHANGELOG.md` when behaviour changes.

By contributing you agree that your contribution is licensed under the MIT License.
