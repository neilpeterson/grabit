# Grabit — Specification

Status: Draft v0.1

## 1. Overview

Grabit is a lightweight, native macOS screen capture utility inspired by Snagit.
It is a menu bar app with global hotkeys. It captures a region, a window, or the
full screen as an image, or records a region as an animated GIF. Every image
gets a 1 px black border and is copied to the clipboard and/or saved as a PNG.

Grabit deliberately implements only a small subset of Snagit features. Speed
and simplicity matter more than breadth.

## 2. Goals

- Fast: from hotkey press to selection overlay in under 200 ms.
- Small: a single native app with no third-party runtime dependencies.
- Predictable: every capture follows the same steps (capture, add border, output).
- Unobtrusive: lives in the menu bar and has no Dock icon by default.

## 3. Non-goals (v1)

- Annotation or markup editor (arrows, text, shapes, blur, crop, and so on).
- Video recording to MP4/MOV.
- Scrolling capture.
- Capture library or history.
- Cloud upload or sharing integrations.
- OCR.
- Platforms other than macOS.

## 4. Platform and technology

| Item | Choice |
|---|---|
| Language | Swift 5.9+ |
| UI | SwiftUI for settings and menus; AppKit for overlays and windows |
| Capture | ScreenCaptureKit (`SCScreenshotManager`, `SCStream`) |
| GIF encoding | ImageIO (`CGImageDestination` with `kUTTypeGIF`) |
| Hotkeys | Carbon `RegisterEventHotKey` (or a small wrapper); no third-party dependency unless agreed |
| Minimum OS | macOS 14 Sonoma |
| Architectures | Apple silicon and Intel (universal) |
| Distribution | Universal ZIP. Ad-hoc locally by default; Developer ID and notarization for public distribution |
| App name / bundle ID | Grabit / `com.neilpeterson.grabit` |
| Debug build | Grabit Debug / `com.neilpeterson.grabit.debug` (separate Screen Recording permission) |

## 5. Functional requirements

### 5.1 App shell

- FR-1: Runs as a menu bar app (`LSUIElement = YES`), so it has no Dock icon.
- FR-2: The menu bar menu has these items: Capture Region, Capture Window,
  Capture Full Screen, Record GIF, Delayed Capture ▸ (3s / 5s / 10s),
  Settings…, and Quit.
- FR-3: Each menu item shows its current global hotkey.
- FR-4: Launch at login is opt-in. Read registration from `SMAppService.mainApp`
  rather than storing a second preference. Link to Login Items when approval is required.

### 5.2 Permissions

- FR-5: Let ScreenCaptureKit request access on first use. If it reports a denial,
  show a menu bar indicator and menu actions for Screen Recording settings and
  revealing the running app in Finder. Never cover the macOS prompt with another
  dialog. Clear the indicator after a successful capture.
- FR-6: Grabit must not crash or hang when permission is denied. It shows a
  clear message instead.

### 5.3 Capture modes

- FR-7 **Region**: A dimmed full-screen overlay appears on every display. The
  user drags to select a rectangle. The overlay shows a crosshair and live
  pixel dimensions. Esc cancels. Releasing the mouse captures the region.
  Selections cannot span displays in v1.
- FR-8 **Window**: Moving the pointer highlights the window under the cursor.
  Clicking captures that window without its drop shadow, so the border
  (FR-20) sits directly on the window edge. Esc cancels.
- FR-9 **Full screen**: Captures the display that contains the mouse pointer.
- FR-10 **Delayed capture**: Menu captures and global hotkeys default to no
  delay. Settings can change this to 3, 5, or 10 seconds. For a one-shot
  override, choose the delay in Delayed Capture, then
  the mode. The menu bar shows the seconds remaining and offers Cancel Delayed
  Capture until the countdown ends.
- FR-11 Captures are taken at native (Retina) pixel resolution.
- FR-12 Grabit's own overlays and HUDs never appear in the captured output.

### 5.4 GIF recording

- FR-13: The user selects a region (same overlay as FR-7), and recording
  starts.
- FR-14: While recording, a menu bar indicator and a floating Stop control
  (excluded from capture) are visible. Pressing the GIF hotkey again or Esc
  stops recording.
- FR-15: Frame rate is configurable (default 10 fps, maximum 30).
- FR-16: The maximum recording length is configurable (1–300 s, default 30 s). When it
  is reached, recording stops automatically.
- FR-17: Optional cap on output size: frames are downscaled so the longest side
  is at most N px including the border (default 1280). Smaller frames are not enlarged.
- FR-18: The GIF loops forever.
- FR-19: The 1 px border (FR-20) is applied to every frame.
- FR-19a: GIF encoding uses ImageIO defaults. There are no palette, dithering,
  or quality controls in v1.

### 5.5 Post-processing

- FR-20 **Auto border**: Every capture (image or GIF frame) gets a 1 px solid
  black border, drawn *outside* the captured pixels, so the output grows by
  2 px in each dimension. The border is on by default. Width (1 to 10 px) and
  color can be changed in Settings. The border is measured in output pixels,
  not points.

### 5.6 Output

- FR-21 **Clipboard**: The resulting PNG image is placed on the pasteboard.
  GIFs are put on the pasteboard by default, as a file URL plus GIF data.
  Clipboard-only mode uses a temporary file for the URL.
- FR-22 **Save to file**: Images are saved as PNG and recordings as GIF to a
  configurable folder (default `~/Pictures/Grabit`). The folder is created if
  it doesn't exist.
- FR-23 The default filename pattern is `Grabit yyyy-MM-dd 'at' HH.mm.ss.png`
  (or `.gif`). Settings uses `Grabit {date} at {time}` with an automatic
  extension. Name collisions get a ` (n)` suffix.
- FR-24 Settings choose the output action: Clipboard, File, or Both. The
  default is Both.
- FR-25 After a capture, show a brief, non-blocking confirmation (sound and/or
  small HUD). Each can be switched off.

### 5.7 Hotkeys

- FR-26 Default global hotkeys. These must not conflict with the built-in macOS
  shortcuts ⌘⇧3/4/5:

  | Action | Default |
  |---|---|
  | Capture Region | ⌃⌥⌘4 |
  | Capture Window | ⌃⌥⌘5 |
  | Capture Full Screen | ⌃⌥⌘3 |
  | Record GIF (start/stop) | ⌃⌥⌘6 |

- FR-27 Record a letter or number with Control, Option or Command and optional
  Shift. Esc cancels. Report conflicts and keep the previous shortcut.
  The GIF shortcut toggles recording after region selection.

### 5.8 Settings

A single SwiftUI Settings window, persisted with `UserDefaults` except for
the macOS-managed login item:

- General: launch at login, sounds, confirmation HUD.
- Capture: default delay.
- Border: enabled, width, color.
- Output: action (Clipboard / File / Both), save folder, filename pattern.
- GIF: fps, max duration, max dimension.
- Hotkeys: recorder for each action.

## 6. Non-functional requirements

- NFR-1: Idle memory under 50 MB; CPU near 0% when idle.
- NFR-2: The app bundle is under 10 MB.
- NFR-3: Works correctly with multiple displays and mixed scale factors.
- NFR-4: No network access.
- NFR-5: Surface errors, including which output succeeded if the other failed.

## 7. Architecture (proposed)

```
Grabit/
  App/            GrabitApp, AppDelegate, MenuBarController
  Capture/        CaptureCoordinator, SelectionOverlay, WindowPicker,
                  ScreenCapturer (ScreenCaptureKit), DelayTimer
  Recording/      GIFRecorder (SCStream), GIFEncoder (ImageIO), RecordingHUD
  Processing/     BorderRenderer (pure CGImage -> CGImage)
  Output/         ClipboardWriter, FileWriter, FilenameFormatter
  Hotkeys/        HotkeyManager
  Settings/       SettingsStore, SettingsView
  Permissions/    PermissionManager
GrabitTests/      Unit tests (BorderRenderer, FilenameFormatter, GIFEncoder, SettingsStore)
```

Pipeline: `Trigger (hotkey/menu) → [Delay] → Select → Capture → BorderRenderer → Output`.

## 8. Acceptance criteria (v1)

- Each capture mode produces a correctly sized PNG (captured size + 2 px per
  dimension) with a black 1 px border. Verified on a Retina display and a
  non-Retina display.
- A GIF recording at 10 fps for 5 s produces a looping GIF with about 50 bordered
  frames.
- Clipboard output can be pasted into Preview, Slack, and Notes.
- Denying Screen Recording permission produces guidance, not a crash.
- Default hotkeys work while another app is focused.

## 9. Milestones

1. M1: Project skeleton, menu bar shell, permissions, full-screen capture, then
   border, then clipboard and file output.
2. M2: Region and window capture, delayed capture.
3. M3: Global hotkeys and Settings window.
4. M4: GIF recording.
5. M5: Polish, launch at login, signing and notarization.

## 10. Decisions

- The app is named Grabit, with bundle ID `com.neilpeterson.grabit`.
- Window captures never include the drop shadow, and there is no setting for it.
- GIFs use ImageIO's default palette and dithering; only dimensions, frame
  rate and duration are configurable.
- GIFs are copied to the clipboard by default, following the output action
  (FR-24).
