# Grabit

A lightweight, native macOS menu bar screen capture tool inspired by Snagit.

## Features

- Capture a region, a window, or the full screen
- Delayed capture (3, 5, or 10 seconds)
- Configurable border (1 px black by default)
- Copy to the clipboard and/or save as PNG
- Customizable global hotkeys

See [SPEC.md](SPEC.md) for the full specification.

## Requirements

- macOS 14 Sonoma or later
- Xcode 15 or later
- Screen Recording permission (System Settings → Privacy & Security)

## Default hotkeys

| Action | Shortcut |
|---|---|
| Capture Region | ⌃⌥⌘4 |
| Capture Window | ⌃⌥⌘5 |
| Capture Full Screen | ⌃⌥⌘3 |
| Record GIF (planned for M4, not active yet) | ⌃⌥⌘6 |

## Building

```sh
brew install xcodegen
xcodegen generate          # creates Grabit.xcodeproj from project.yml
xcodebuild -scheme Grabit -derivedDataPath build test
xcodebuild -scheme Grabit -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Grabit.app
```

Or open `Grabit.xcodeproj` in Xcode after running `xcodegen generate`.

On first capture, macOS asks for Screen Recording permission. Turn on Grabit
in System Settings → Privacy & Security → Screen & System Audio Recording,
then quit and reopen the same build. Xcode's Debug build has a separate
permission entry, **Grabit Debug**. For Release, reopen the app with
`open build/Build/Products/Release/Grabit.app`.

If the camera shows **!**, respond to the macOS prompt first. Grabit's menu
also offers **Open Screen Recording Settings…** and **Show This Grabit in Finder**.
The indicator clears on the next successful capture.

Local builds use ad-hoc signing, so changing the executable can invalidate
the previous permission. For a consistent identity across rebuilds, use the
same Apple Development certificate and team, for example by adding
`CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM=YOUR_TEAM_ID` to the
Release `xcodebuild` command once the certificate is installed.

If permission is on but Grabit keeps asking after an ad-hoc rebuild, quit
Grabit, remove only its entry with the minus button, then use the plus
button to add the exact app you want to run. Enable it and reopen that copy.

## Taking a screenshot

Click the camera in the menu bar. Choose **Capture Region** and drag, **Capture
Window** and click a highlighted window, or **Capture Full Screen** for the
display under the pointer. Press Esc to cancel region or window selection.

For a countdown, choose **Delayed Capture** → **3, 5, or 10 Seconds** → a mode.
Click the camera during the countdown to select **Cancel Delayed Capture**.

By default, Grabit adds a 1 px black border, copies the image to the clipboard,
and saves a PNG in `~/Pictures/Grabit`.

## Settings

Click the camera → **Settings…**. Changes apply immediately and persist across launches.

- **General** controls the sound and brief confirmation independently.
- **Capture** sets the default delay for shortcuts and menu captures. An explicit
  **Delayed Capture** choice overrides it for one shot.
- **Border** lets you disable the border or change its color and width (1–10 px).
- **Output** chooses Clipboard, File, or Both, the folder, and the filename.
  For example, `Demo {date} at {time}` becomes `Demo 2026-12-28 at 10.51.32.png`.
- **Hotkeys** lets you click a shortcut and press a letter or number with Control,
  Option, or Command. Shift is optional. Esc cancels; Reset restores the default.

See [TASKS.md](TASKS.md) for progress.
