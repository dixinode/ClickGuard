# Testing ClickGuard

## Automated tests

```bash
swift test
```

33 XCTest cases, no system permissions needed:

| Suite | What it covers |
| --- | --- |
| `DragFilterTests` (24) | Every gesture sequence below, plus a generative check of 4 seeds × 20,000 random events |
| `FilterSettingsTests` (3) | Corrupted settings (strings, NaN, out of range, junk in the exclusion list) and the exclusion rule |
| `LocalizationTests` (6) | English by default; every key exists and is non-empty in every language; format specifiers match English; non-English tables are really translated |

Gesture sequences (coordinates relative to the press, radius 4):

| Sequence | Expected |
| --- | --- |
| down → up, no movement | Both pass, state Idle |
| down → drag (1,1) → drag (4,0) → up (2,0) | Both drags dropped; the release passes, or is moved to the press point in correction mode |
| down → drag (3,3) → drag (0,0) → up | Both drags pass; coming back does not re-arm the filter |
| down → drag (5,0) → up | The first drag beyond the radius passes immediately |
| down → 100 oscillations between −2 and +2 → up | No drag gets through |
| down → steps 1…8 along X → up | Steps 5…8 pass |
| down → up (8,0) with no drag | The real release position is kept |
| Two down/up pairs (click count 1 and 2) | Both pairs pass untouched |
| Modifier at the press or during Pending | Full bypass from that moment until the release |
| Radius changed mid-gesture | The new radius applies from the next press |
| Pause, tap failure, lost release, new press, lone release | State recovers; no button event is lost |
| Excluded app, focus change, negative and fractional coordinates | Bypass rules hold; no rounding |

Generative invariants: only `leftDragged` inside Pending can be dropped; after crossing the threshold nothing is dropped until the next press; every press and release produces exactly one output event; release correction only happens from Pending and only to the press point.

## Build check

```bash
rm -rf .build dist && scripts/build_app.sh
```

Builds without compiler warnings; `codesign --verify --strict` passes. GitHub Actions runs the same script on every push to `main` and on pull requests.

## Interface check in every language

The app can open its windows at launch and save PNGs of them, which needs no Screen Recording permission:

```bash
for L in en lt ru; do
  defaults write io.github.dixinode.ClickGuard language -string $L
  open -n --env CLICKGUARD_OPEN=test,exclusions --env CLICKGUARD_SNAPSHOT_DIR=/tmp dist/ClickGuard.app
  sleep 5; pkill -x ClickGuard
done
defaults write io.github.dixinode.ClickGuard language -string en
```

This writes `/tmp/test-<lang>.png` and `/tmp/exclusions-<lang>.png`. The menu itself cannot be captured this way; check it by hand.

## Manual acceptance on a Mac

These need a real mouse and a person:

1. Grant Accessibility access; the status turns “Active”.
2. In the test window, make 30 ordinary clicks on the square with the filter off and 30 with it on. Repeat on browser tabs and on copies of files in Finder. Then make 10 clicks with a deliberate tiny movement. With diagnostics on, “Confirmed movements inside the radius” must show 0 false moves.
3. Make 10 fast and 10 slow drags beyond the radius: reorder tabs, move a file copy, move and resize a window, select a short piece of text. Every drag must start with a single press.
4. Double-click, triple-click, Shift-select, Command-click a link, Control-click, Option-drag, context menu, long press.
5. With Mos (or another scroll tool) running: vertical scrolling, Option to speed up, Shift for horizontal, scrolling with the left button held.
6. Built-in trackpad vs. mouse; a second display with a different scale and crossing between displays.
7. Launch without access, deny, grant, revoke; sleep and wake; quit during a gesture; relaunch. Quitting must fully restore normal input.
8. Switch the language from the menu: the menu, the test window and the excluded apps window change immediately.
9. Activity Monitor: no CPU use while idle, no memory growth.

Acceptance: all automated tests pass; 0 false moves out of 10 confirmed movements inside the radius; 20 of 20 deliberate drags complete with one press; no lost or duplicated clicks.

## Results log

| Date | macOS, Mac, device, app | Scroll tool | Radius / mode | False moves / clicks | Drags OK / attempts | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| 2026-12-17 | Automated only | — | 4 pt / suppress | — | — | 33/33 tests pass; release build clean; windows rendered in EN, LT, RU |
