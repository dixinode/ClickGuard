# ClickGuard

[![build](https://github.com/dixinode/ClickGuard/actions/workflows/build.yml/badge.svg)](https://github.com/dixinode/ClickGuard/actions/workflows/build.yml)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

A tiny macOS menu bar utility that stops ordinary clicks from turning into accidental drags.

![ClickGuard menu in Lithuanian: tolerance radius slider, test window, excluded apps, open at login and language switch](docs/images/clickguard-lt.png)

With some mice, the pointer moves by a point or two while you press the left button. macOS treats that as the start of a drag, so a browser tab jumps out of the tab bar, a file nudges in Finder, or an object shifts in an editor. ClickGuard ignores these tiny movements between press and release. When you drag on purpose, the drag starts as soon as the pointer leaves a small tolerance radius.

- No click delay: presses and releases are passed through immediately.
- Only the left button is touched. Right and middle buttons, scrolling (Mos and similar apps keep working), the keyboard and system gestures are left alone.
- No network access, accounts, telemetry or third-party dependencies.
- Interface in English, Lithuanian and Russian.

## How it works

On every left-button press ClickGuard remembers the press point. While the pointer stays within radius **R** of that point (4 pt by default), `leftMouseDragged` events are dropped. As soon as the distance exceeds R, that event and every following one until the release are passed through unchanged, even if the pointer comes back. The press and the release are never dropped or delayed.

- Holding Shift, Control, Option or Command at the press, or pressing one during the gesture, turns the filter off until the release. Caps Lock is ignored.
- A radius change applies from the next press.
- Applies to every device that produces a left click (mouse, trackpad including tap-to-click and three-finger drag, stylus). A single Quartz event cannot reliably tell devices apart.
- Release-point correction is an experimental mode and is off by default. It moves the release to the press point, only when the gesture stayed inside the radius.

The filter is a small deterministic state machine (`Sources/ClickGuardCore/DragFilter.swift`) with no AppKit dependency and full unit-test coverage. The event tap runs on its own thread with its own run loop. The callback does no disk, network, UserDefaults, Accessibility or UI work.

## Requirements

- macOS 13 Ventura or later, Apple Silicon or Intel.
- To build: Xcode or the Command Line Tools with Swift 5.9 or later.

## Download

Grab `ClickGuard.app.zip` from the [latest release](https://github.com/dixinode/ClickGuard/releases/latest), unzip it and move `ClickGuard.app` to `Applications` or `~/Applications`. It is a universal app for Apple Silicon and Intel Macs.

Release builds are ad hoc signed, not notarized, so macOS blocks the first launch. Open it once like this:

1. Double-click `ClickGuard.app`; macOS says it cannot verify the developer. Press **Done**.
2. Open System Settings → Privacy & Security, scroll down and press **Open Anyway** next to ClickGuard.
3. Confirm with **Open Anyway** (and your password or Touch ID).

Or, from Terminal, after checking the source:

```bash
xattr -dr com.apple.quarantine /Applications/ClickGuard.app
```

If you would rather not trust a downloaded binary, build it yourself; it takes about a minute.

## Build and install

```bash
git clone https://github.com/dixinode/ClickGuard.git
cd ClickGuard
scripts/build_app.sh
scripts/install.sh
open ~/Applications/ClickGuard.app
```

`build_app.sh` runs the unit tests, builds a release binary, packages `dist/ClickGuard.app`, draws the icon, signs the app and verifies the signature. Without a certificate the signature is ad hoc. To sign with your own identity:

```bash
CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" scripts/build_app.sh
```

`install.sh` puts a single copy into `~/Applications/ClickGuard.app` and never overwrites a different app with the same name.

Each push to `main` and every pull request is also built by GitHub Actions.

To run only the tests:

```bash
swift test
```

## First launch: Accessibility access

ClickGuard needs **Accessibility** access to modify mouse events. It never asks for Input Monitoring, Screen Recording or Full Disk Access, and never edits the privacy database.

1. The menu bar shows a warning icon and the status “ClickGuard · Needs access”. The menu works, but filtering is off.
2. Choose **Grant access…**, read the explanation and press **Continue**.
3. In System Settings → Privacy & Security → Accessibility, turn on ClickGuard.
4. Back in the menu, the status changes to “Active” on its own. If it does not, choose **Check again**, then **Relaunch ClickGuard**.

> **Ad hoc signatures and rebuilds.** macOS ties the permission to the app's code signature. After every ad hoc rebuild it treats the app as new: remove the old ClickGuard entry with the “−” button and enable the new one. A stable developer certificate avoids this.

## Menu

| Item | What it does |
| --- | --- |
| ClickGuard · Active / Paused / Needs access / Error | The actual state, with the reason below when there is one |
| Protect against accidental drags (P) | Pause and resume. Remembered across launches. While paused, the event tap is removed completely |
| Tolerance radius · N pt | Slider from 1 to 15. With the menu open, `=` and `-` change it by 1 |
| Reset radius to 4 pt | Leaves exclusions and login settings alone |
| Test a click… (T) | A test window with a button, a draggable “tab”, a text field and an A/B switch |
| Excluded apps… (E) | Apps where ClickGuard does not filter. Added by choosing an .app; the bundle ID is shown |
| Open at login | Uses `SMAppService`. If macOS asks for approval, the item opens Login Items settings |
| Language | English, Lietuvių, Русский. English is the default; the change applies immediately |
| Resume filter | Shown when macOS disabled the filter |
| Quit ClickGuard (⌘Q) | Restores normal input immediately |

## Choosing the radius

The radius is a distance on the desktop in points, not physical Retina pixels. Compare 2, 4 and 6 pt in the test window and pick the smallest value that feels comfortable.

- If tabs still jitter, increase it by 1.
- If it is hard to start a text selection, decrease it by 1.

A deliberate movement shorter than the radius is also ignored. That is the trade-off.

## The “Test a click” window

- **Mode**: Off, Suppress drags, Suppress + correct release. **A/B (⌘B)** switches between Off and the last enabled mode.
- The blue “Tab” square moves with every drag event that reaches AppKit. A *false move* means the square moved, but no farther than the radius. A *drag* means it moved farther than the radius in one press.
- **Filter diagnostics** shows what arrived before the filter: drag events, how many were dropped, the maximum deviation. These are session totals kept in memory only. No coordinates, history or window titles are stored.

## Excluded apps

Add apps here if they rely on very small drags and the filter gets in the way: EDA and CAD tools, slicers, graphics editors, DAWs, games, remote desktop clients. Nothing is added automatically. The app is taken from the event's target process (so a click into an inactive window is handled correctly). If macOS does not report the target, the active app is used.

## Working alongside Mos and other scroll tools

ClickGuard only taps the left mouse button, so scroll utilities such as Mos are unaffected. Check vertical scrolling, Option to speed up, Shift for horizontal scrolling, and scrolling with the left button held. Then launch the apps in the opposite order and check again.

## Privacy

- Settings live in `UserDefaults` (`io.github.dixinode.ClickGuard`): enabled, radius, exclusions, experimental mode, language.
- Diagnostics are off by default, kept in memory and limited to session totals.
- No network requests of any kind.

## Uninstall and rollback

- If it gets in the way, pause it or quit it from the menu.
- If the menu is unavailable, quit ClickGuard in Activity Monitor, or from Terminal:

```bash
pkill -x ClickGuard
```

To remove the app completely:

1. Turn off **Open at login** in the menu.
2. Quit ClickGuard.
3. Delete `~/Applications/ClickGuard.app`.
4. In System Settings → Privacy & Security → Accessibility, remove only the ClickGuard entry.
5. Optionally, delete the settings:

```bash
defaults delete io.github.dixinode.ClickGuard
```

## Project layout

```
Package.swift                          SwiftPM: ClickGuardCore, ClickGuard, tests
Sources/ClickGuardCore/
  DragFilter.swift                     deterministic filter state machine (no AppKit)
  FilterSettings.swift                 settings ranges, exclusion rule
  Localization.swift                   English, Lithuanian and Russian strings
Sources/ClickGuard/
  EventTapService.swift                Quartz event tap on a dedicated run-loop thread
  Permissions.swift                    Accessibility check and prompt
  AppContext.swift                     active app and excluded PIDs
  Settings.swift                       UserDefaults with range checks
  LoginItem.swift                      SMAppService.mainApp
  StatusMenu.swift                     menu bar icon and menu
  TestWindow.swift                     “Test a click” window
  ExclusionsWindow.swift               excluded apps window
  AppController.swift                  state and lifecycle
Tests/ClickGuardCoreTests/             state machine, settings and localization tests
Resources/Info.plist                   LSUIElement menu bar app
scripts/                               build, install, icon
docs/TESTING.md                        test plan and results
```

## Known limitations

- The filter cannot fix a pointer that moves before the press or after the release, or a mouse switch that bounces (two clicks per press). Those are hardware issues.
- Apps that read the physical pointer position on their own may still see the tiny movement. Add them to the excluded apps.
- Ad hoc builds need Accessibility access again after every rebuild.
- Distributing builds to other Macs without warnings needs a Developer ID signature and notarization.

## Contributing

Bug reports, translations and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
