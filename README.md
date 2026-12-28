# Grabit

A lightweight, native macOS menu bar screen capture tool inspired by Snagit.

## Features (planned v1)

- Capture a region, a window, or the full screen
- Delayed capture (3, 5, or 10 seconds)
- Record a region as an animated GIF
- Automatic 1 px black border on every capture
- Copy to the clipboard and/or save as PNG
- Global hotkeys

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
| Record GIF (start/stop) | ⌃⌥⌘6 |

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
then quit and reopen Grabit.

## Status

Milestone M1 is done: the menu bar app can capture the full screen. See
[TASKS.md](TASKS.md) for progress.
