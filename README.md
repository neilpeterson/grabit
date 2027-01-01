# Grabit

A lightweight, native macOS menu bar screen capture tool inspired by Snagit.

## Features

- Capture a region, a window, or the full screen
- Delayed capture (3, 5, or 10 seconds)
- Configurable border (1 px black by default)
- Add arrows and text or blur rectangular and oval areas on the latest screenshot
- Record a region, window, or full screen as a looping GIF and cut out mistakes
- Copy to the clipboard and/or save as PNG or GIF
- Customizable global hotkeys and optional launch at login

See [SPEC.md](SPEC.md) for the full specification.

## Installation

Grabit runs on macOS 14 Sonoma or later on Apple silicon and Intel Macs.
Download `Grabit.zip` from [GitHub Releases](https://github.com/neilpeterson/grabit/releases)
when available, not the automatically generated source code ZIP.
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
| Start a region GIF / stop any GIF | ⌃⌥⌘6 |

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
For **Capture Window**, the border follows the window's corners and leaves
the area outside them transparent.

## Viewing and editing a screenshot

Capture as usual. Your original is copied or saved immediately. Click **View**
on the confirmation to inspect it without drawing, or **Edit** to start marking
it up. From the viewer, click **Edit** to switch tools on, or close the window
(Esc) to leave the clipboard unchanged. After the four-second confirmation disappears, use
**View Last Screenshot…** or **Edit Last Screenshot…** from the camera menu.
Both work even if confirmations are off. Grabit keeps the last
screenshot in memory until the next screenshot or quit. GIFs don't replace it.

The tools are in the window's toolbar; hover over an icon to see its name.
Drag **Arrow** from the tail to the tip. Choose **Square Blur** for a rectangle
or **Round Blur** for an oval, then drag across the area to blur. Select **Text**
and click where you want the annotation, type your text, then click **Add**.

Drag an existing arrow, text label, or blur to reposition it. Moving a blur
restores the old area and blurs the new one. Select text or an arrow and drag
its rotation handle to turn it.

Use **Undo** (⌘Z) to reverse the last edit, move, or rotation. **Copy** (Return)
puts the full-resolution edited PNG on the clipboard and closes the editor.
Esc or closing the window leaves the clipboard unchanged. Neither replaces the saved PNG.

Blur is not secure redaction. The original may already be on disk or in
clipboard history.

## Recording a GIF

Choose **Record GIF** → **Region** to drag a rectangle, **Window** to click
a window, or **Full Screen** to record the display under the pointer.
**⌃⌥⌘6** starts region selection. For a countdown, use **Delayed Capture** →
a delay → **Record GIF**. Esc cancels selection.

A live outline marks the recording area and follows a window as it moves.
The outline lets clicks through. Neither it nor the Stop button appears in
the GIF. Press Esc or **⌃⌥⌘6**, or click **Stop Recording** to finish.
Grabit records the cursor but not audio.

The looping GIF uses your border, output folder, and filename settings.
Clipboard output includes GIF data and a file URL. In Clipboard-only mode,
the URL points to a temporary file, not your screenshots folder.

## Editing a GIF

Click **Edit** on the recording confirmation or choose **Edit Last GIF…**.
Drag the timeline handles around the mistake. **Delete Selection** removes
the frames highlighted in blue, including both endpoints, and joins the remaining
parts without a pause. Use the previous and next frame buttons to inspect
the join. At least one frame must remain.

Repeat to remove more mistakes or use **Undo** (⌘Z). **Export GIF** sends the result
to your configured destinations without overwriting the original file.
**Cancel** discards the edits. **Edit Last GIF…** reopens the original recording.

## Settings

Click the camera → **Settings…**. Changes apply immediately and persist across launches.

- **General** lets you choose **System** (follow macOS), **Light**, or **Dark**
  for Grabit without changing captured images. It also controls sound, brief
  confirmation, and launch at login. Launch at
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

## GitHub releases

Set `MARKETING_VERSION` in `project.yml`, increment `CURRENT_PROJECT_VERSION`,
and merge the changes to `main`. From the intended release commit, push a
matching version tag (for example, `git tag v0.1.0 && git push origin v0.1.0`).
GitHub Actions runs the tests, verifies both architectures and the app version,
and creates a **draft** with generated notes, a test ZIP and a SHA-256 checksum.
It does not publish or submit anything to Apple.

Before publishing, use a clean checkout of that tag with Developer ID signing
configured as above. Run `./scripts/package.sh --notarize Grabit-notary`, then
`(cd build && shasum -a 256 Grabit.zip > Grabit.zip.sha256)`. In the draft,
delete both `-local` assets, attach `Grabit.zip` and `Grabit.zip.sha256`,
remove the maintainer warning, review the notes, and click **Publish release**.
