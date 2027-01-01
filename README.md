# Grabit

A lightweight, native macOS menu bar screen capture tool inspired by Snagit.

## Features

- Capture a region, a window, or the full screen
- Delayed capture (3, 5, or 10 seconds)
- Configurable border (1 px black by default)
- Add arrows and text or blur rectangular and oval areas
- Go back to your last 10 screenshots
- Record a region, window, or full screen as a looping GIF and cut out mistakes
- Copy to the clipboard and/or save as PNG or GIF
- Customizable global hotkeys and optional launch at login

See [SPEC.md](SPEC.md) for the full specification.

## Installation

Grabit runs on macOS 14 Sonoma or later on Apple silicon and Intel Macs.

1. Download `Grabit.zip` from the [latest release](https://github.com/neilpeterson/grabit/releases/latest),
   not the automatically generated source code ZIP.
2. Open the ZIP and move **Grabit.app** to **Applications**, then open it there.
3. Grabit isn't notarized by Apple, so macOS blocks it the first time. Go to
   **System Settings → Privacy & Security** and click **Open Anyway**.
4. Look for the camera in the menu bar, not the Dock. Take a capture and allow
   Screen Recording when macOS asks.

To update, quit Grabit and replace it with the new version. Your settings and
Screen Recording access carry over.

## Default hotkeys

| Action | Shortcut |
|---|---|
| Capture Region | ⌃⌥⌘4 |
| Capture Window | ⌃⌥⌘5 |
| Capture Full Screen | ⌃⌥⌘3 |
| Start a region GIF / stop any GIF | ⌃⌥⌘6 |

## Building

Install Xcode 26 or later. To build from source:

```sh
brew install xcodegen
xcodegen generate          # creates Grabit.xcodeproj from project.yml
xcodebuild -scheme Grabit -derivedDataPath build test
scripts/setup-signing.sh   # once, creates a local signing certificate
scripts/try.sh             # builds and runs Grabit
```

Or open `Grabit.xcodeproj` in Xcode after running `xcodegen generate`.

## Screen Recording permission

On first capture, macOS asks for Screen Recording permission. Turn on Grabit
in System Settings → Privacy & Security → Screen & System Audio Recording,
then quit and reopen Grabit. Xcode's Debug build has a separate permission
entry, **Grabit Debug**.

If the camera shows **!**, respond to the macOS prompt first. Grabit's menu
also offers **Open Screen Recording Settings…** and **Show This Grabit in Finder**.
The indicator clears on the next successful capture.

If the switch is on but Grabit keeps asking, the running copy is signed
differently from the one you approved. See [Development](#development).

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

## Editing and browsing screenshots

Capture as usual. Your original is copied or saved immediately. Click **Edit**
on the confirmation to open it, or choose **Edit Last Screenshot…** from the
camera menu at any time. Opening a screenshot changes nothing; press Esc to close it.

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
clipboard history, and Grabit keeps it with your previous screenshots.

### Previous screenshots

Your last 10 screenshots appear along the bottom of the editor. Click one or
press the Left and Right arrow keys to move between them. Edits stay in place while you
move around, until you close the window.

They stay on your Mac after you quit or update Grabit, including captures
sent only to the clipboard. To keep more or fewer, or to clear them, go to
**Settings → Capture**. Files in your save folder aren't affected.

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
the highlighted frames, including both endpoints, and joins the remaining
parts without a pause. Use the previous and next frame buttons to inspect
the join. At least one frame must remain.

Double-click either blue handle to bring the other one to it. While they're
together, drag the grip below to move both, or click it and use the arrow keys. Drag
either handle by itself to widen the selection again.

Repeat to remove more mistakes or use **Undo** (⌘Z). **Export** (Return) sends the result
to your configured destinations without overwriting the original file.
Esc or closing the window discards the edits. **Edit Last GIF…** reopens the original recording.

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

## Development

macOS ties Screen Recording access to an app's signature, so every copy of
Grabit has to be signed with the same certificate. `scripts/setup-signing.sh`
creates a free self-signed one in your login keychain. No Apple Developer
membership is needed. The other scripts sign with it, and stop before changing
anything if a build wouldn't keep your existing access.

- `scripts/try.sh` builds your working copy and runs it in place of the
  installed app. `scripts/try.sh --done` goes back to the installed one.
- `scripts/release.sh 0.2.0` tests, builds, signs and publishes a GitHub release
  from an up-to-date `main`, then installs it on this Mac. It needs the
  [GitHub CLI](https://cli.github.com).
- `scripts/install.sh` installs the latest release, or a given version such as
  `scripts/install.sh 0.1.0`. The previous version is kept in `build/previous`.

Only someone with the certificate can make a release that updates existing
installs smoothly. If it is lost or replaced, everyone has to approve Screen
Recording once more. Xcode's own Debug builds can use a different certificate:
set `CODE_SIGN_IDENTITY` and `DEVELOPMENT_TEAM` in `Signing.local.xcconfig`.

GitHub Actions runs the tests on pull requests and on `main`.
