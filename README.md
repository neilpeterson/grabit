# Grabit

A lightweight, native macOS menu bar screen capture tool inspired by Snagit.

## Features

- Capture a region, a window, or the full screen
- Delayed capture (3, 5, or 10 seconds)
- Configurable border (1 px black by default)
- Record a region as a looping GIF
- Copy to the clipboard and/or save as PNG or GIF
- Customizable global hotkeys and optional launch at login

See [SPEC.md](SPEC.md) for the full specification.

## Installation

Grabit runs on macOS 14 Sonoma or later on Apple silicon and Intel Macs.
Quit any running copy, extract the ZIP, move **Grabit.app** to **Applications**,
then open it there. Look for the camera in the menu bar, not the Dock.
Use the same copy for Screen Recording permission and launch at login.
`Grabit-local.zip` is for the build Mac, not a notarized public download.

## Default hotkeys

| Action | Shortcut |
|---|---|
| Capture Region | ⌃⌥⌘4 |
| Capture Window | ⌃⌥⌘5 |
| Capture Full Screen | ⌃⌥⌘3 |
| Record GIF (start/stop) | ⌃⌥⌘6 |

## Building

Install Xcode 15 or later. To build from source:

```sh
brew install xcodegen
xcodegen generate          # creates Grabit.xcodeproj from project.yml
xcodebuild -scheme Grabit -derivedDataPath build test
xcodebuild -scheme Grabit -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Grabit.app
```

Or open `Grabit.xcodeproj` in Xcode after running `xcodegen generate`.

## Screen Recording permission

On first capture, macOS asks for Screen Recording permission. Turn on Grabit
in System Settings → Privacy & Security → Screen & System Audio Recording,
then quit and reopen the same build. Xcode's Debug build has a separate
permission entry, **Grabit Debug**. For Release, reopen the app with
`open build/Build/Products/Release/Grabit.app`.

If the camera shows **!**, respond to the macOS prompt first. Grabit's menu
also offers **Open Screen Recording Settings…** and **Show This Grabit in Finder**.
The indicator clears on the next successful capture.

Local builds default to ad-hoc signing. Changing the executable can invalidate
the previous permission. See [Signing and packaging](#signing-and-packaging)
to keep the same signing identity across Release builds.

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

## Recording a GIF

Choose **Record GIF** or press **⌃⌥⌘6**, then drag to select a region.
Esc cancels the selection. Once recording starts, press Esc or the shortcut
again, or click **Stop Recording**. Grabit records the cursor but not audio.

The looping GIF uses your border, output folder, and filename settings.
Clipboard output includes GIF data and a file URL. In Clipboard-only mode,
the URL points to a temporary file, not your screenshots folder.

## Settings

Click the camera → **Settings…**. Changes apply immediately and persist across launches.

- **General** controls launch at login, sound, and brief confirmation. Launch at
  login is opt-in. If approval is required, follow the link to Login Items.
- **Capture** sets the default delay for shortcuts and menu captures. An explicit
  **Delayed Capture** choice overrides it for one shot.
- **Border** lets you disable the border or change its color and width (1–10 px).
- **Output** chooses Clipboard, File, or Both, the folder, and the filename.
  For example, `Demo {date} at {time}` becomes `Demo 2026-12-28 at 10.51.32.png`.
- **GIF** controls frame rate (10 fps), automatic stop (30 seconds), and the
  optional longest-side limit (1280 px including the border).
- **Hotkeys** lets you click a shortcut and press a letter or number with Control,
  Option, or Command. Shift is optional. Esc cancels; Reset restores the default.

See [TASKS.md](TASKS.md) for progress.

## Signing and packaging

Run `./scripts/package.sh` to build and verify a universal `build/Grabit-local.zip`.
The default command does not submit anything to Apple for notarization.

To use a persistent identity, install an Apple Development signing certificate
with its private key in Keychain. Create `Signing.local.xcconfig` beside
`project.yml` (ignored by Git) with your team ID:

```xcconfig
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

Release builds use these settings; Debug remains ad-hoc. Changing signing
identities may require granting Screen Recording access once more.

For distribution outside the App Store, use `Developer ID Application` instead
of `Apple Development`, with a matching certificate and team. Configure a
Keychain profile with `xcrun notarytool store-credentials Grabit-notary`.
Then run `./scripts/package.sh --notarize Grabit-notary`. This submits the
signed app to Apple, waits for review, staples and validates the ticket, and
checks Gatekeeper before producing `build/Grabit.zip`. Keep credentials out
of the repository.
