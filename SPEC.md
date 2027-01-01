# Grabit — Specification

Status: Personal builds. Public release and remaining manual checks are
tracked in [TASKS.md](TASKS.md).

## 1. Overview

Grabit is a lightweight, native macOS screen capture utility inspired by Snagit.
It is a menu bar app with global hotkeys. It captures a region, a window, or the
full screen as an image or as an animated GIF. Every image
gets a 1 px black border and is copied to the clipboard and/or saved as a PNG.

Grabit deliberately implements only a small subset of Snagit features. Speed
and simplicity matter more than breadth.

## 2. Goals

- Fast: from hotkey press to selection overlay in under 200 ms.
- Small: a single native app with no third-party runtime dependencies.
- Predictable: every capture follows the same steps (capture, add border, output).
- Unobtrusive: lives in the menu bar and has no Dock icon by default.

## 3. Non-goals (v1)

- Freehand drawing, standalone shape drawing, cropping, and GIF editing beyond
  frame cuts.
- Video recording to MP4/MOV.
- Scrolling capture.
- A capture library with search, folders or unlimited history. Grabit keeps only
  a short list of recent screenshots (FR-48).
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
| Distribution | Universal ZIP on GitHub Releases, signed with one self-signed certificate for every build. Not notarized |
| App name / bundle ID | Grabit / `com.neilpeterson.grabit` |
| Debug build | Grabit Debug / `com.neilpeterson.grabit.debug` (separate Screen Recording permission) |

`scripts/release.sh` publishes `vMAJOR.MINOR.PATCH` releases with the ZIP, a
SHA-256 checksum and generated notes, then installs the download. Updates keep
Screen Recording access because the signing identity never changes. First-time
users must choose Open Anyway in System Settings.

## 5. Functional requirements

### 5.1 App shell

- FR-1: Runs as a menu bar app (`LSUIElement = YES`), so it has no Dock icon.
- FR-2: The menu bar menu has these items: Capture Region, Capture Window,
  Capture Full Screen, Record GIF, Delayed Capture ▸ (3s / 5s / 10s),
  Edit Last Screenshot…, Edit Last GIF…, Settings…, and Quit.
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
  (FR-20) follows the window's rounded or square corners. Pixels outside
  the outline remain transparent. Other capture modes keep rectangular borders. Esc cancels.
- FR-9 **Full screen**: Captures the display that contains the mouse pointer.
- FR-10 **Delayed capture**: Menu captures and global hotkeys default to no
  delay. Settings can change this to 3, 5, or 10 seconds. For a one-shot
  override, choose the delay in Delayed Capture, then
  the mode. The menu bar shows the seconds remaining and offers Cancel Delayed
  Capture until the countdown ends.
- FR-11 Captures are taken at native (Retina) pixel resolution.
- FR-12 Grabit's own overlays and HUDs never appear in the captured output.

### 5.4 GIF recording

- FR-13: Record a region (same overlay as FR-7), window, or full display
  (FR-39). The existing GIF shortcut starts region selection.
- FR-14: While recording, a live outline, menu bar indicator, and floating Stop control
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
  The GIF shortcut starts region selection or stops any active GIF recording.

### 5.8 Settings

A single SwiftUI Settings window, persisted with `UserDefaults` except for
the macOS-managed login item:

- General: theme (FR-31), launch at login, sounds, confirmation HUD.
- Capture: default delay, number of previous screenshots to keep, and clearing them.
- Border: enabled, width, color.
- Output: action (Clipboard / File / Both), save folder, filename pattern.
- GIF: fps, max duration, max dimension.
- Hotkeys: recorder for each action.
- About: app icon, version and build number, and links to the project (FR-52).

FR-31: Settings → General → Theme offers System (follow macOS, the default),
Light, and Dark. The selection applies immediately to Grabit's interface,
including the editor and confirmation HUD, and persists across
launches. It does not change captured pixels or border colors.

### 5.9 Optional screenshot editing

- FR-28: Deliver the original immediately using the configured destinations.
  Offer Edit on the confirmation and Edit Last Screenshot in the menu, even
  when confirmations are disabled. Opening a screenshot does not change the
  clipboard or saved file.
- FR-29: Drag from tail to tip for a red arrow or across a selected area for
  Gaussian blur. Allow repeated edits and undo. The editor scales the preview
  to fit but renders at original pixel dimensions with no additional border.
- FR-30: Copy places a flattened PNG on the clipboard and closes the editor.
  Esc or closing the window discards the edits. Neither action rewrites saved files. Blur is a
  visual effect, not secure redaction.

## 6. Non-functional requirements

- NFR-1: Idle memory under 50 MB; CPU near 0% when idle.
- NFR-2: The app bundle is under 10 MB.
- NFR-3: Works correctly with multiple displays and mixed scale factors.
- NFR-4: No network access.
- NFR-5: Surface errors, including which output succeeded if the other failed.

## 7. Architecture

```
Grabit/
  App/            GrabitApp, AppDelegate, MenuBarController
  Capture/        CaptureCoordinator, SelectionOverlay, WindowPicker,
                  ScreenCapturer (ScreenCaptureKit), DelayTimer
  Recording/      GIFRecorder (SCStream), GIFEncoder (ImageIO), RecordingHUD
  Processing/     BorderRenderer, MarkupRenderer, TextAnnotation, GIFRecording
  Editing/        ScreenshotEditor, ScreenshotStrip, GIFEditor
  Interface/      InterfaceStyle (shared window styling and toolbar items), HUD
  Output/         ClipboardWriter, FileWriter, FilenameFormatter, ScreenshotHistory
  Hotkeys/        HotkeyManager
  Settings/       SettingsStore, SettingsView, SettingsWindow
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
- Cutting a middle range preserves the other frames in order, with their
  timing and loop behavior intact. A cut cannot remove every frame.
- Text and blur edits can be undone independently. Round blur leaves the
  corners of the selection untouched. Copy preserves the PNG dimensions.
- Repositioning a blur restores its former location and blurs the destination.
  Copied images include transformed annotations but no editing handles.
- Record a region, window, and full display. The live outline must match
  the target and disappear on stop, without appearing in any GIF frames.
- Clipboard output can be pasted into Preview, Slack, and Notes.
- Denying Screen Recording permission produces guidance, not a crash.
- Default hotkeys work while another app is focused.

## 9. Milestones

1. M1: Project skeleton, menu bar shell, permissions, full-screen capture, then
   border, then clipboard and file output.
2. M2: Region and window capture, window-aware borders, delayed capture.
3. M3: Global hotkeys and Settings, including System, Light, and Dark themes.
4. M4: GIF recording.
5. M5: Polish, launch at login, self-signed GitHub releases and local updates.
6. M6: Optional screenshot editing with arrows and blur.
7. M7: GIF cuts, white app icon, blur shapes, and text (see §11).
8. M8: Annotation transforms and GIF recording targets (see §12).
9. M9: Non-destructive GIF timeline deletion and repeated edits (FR-40).
10. M10: Consistent native interface across all screens (see §14).
11. M11: One screenshot window with previous screenshots (see §15).
12. M12: Joined selection handles in the GIF editor (see §16).
13. M13: About tab (see §17).

## 10. Decisions

- The app is named Grabit, with bundle ID `com.neilpeterson.grabit`.
- Window captures never include the drop shadow, and there is no setting for it.
- GIFs use ImageIO's default palette and dithering; only dimensions, frame
  rate and duration are configurable.
- GIFs are copied to the clipboard by default, following the output action
  (FR-24).

## 11. Editing and app icon (M7)

- FR-32 **Animated GIF editor:** Use a range slider to select a contiguous
  span of frames. Delete Selection removes the selected frames, keeping the remaining
  frames in order with their original timing and loop behavior.
  Open from the recording confirmation or
  Edit Last GIF. Send the result to the configured destinations without
  replacing the original recording or the last screenshot.
- FR-33 **App icon:** Use the [white icon with fine black line art](docs/icon-white.png)
  at all macOS app icon sizes. Keep the menu bar camera as a template image.
- FR-34 **Blur shapes:** Square uses a square-cornered rectangle and Round
  uses an ellipse inside the dragged bounds. Blur only the selected area.
  These are masks, not drawn shapes.
- FR-35 **Text:** Allow users to place text on a screenshot, undo it,
  and include it in the copied PNG without changing the saved original.

## 12. Annotation transforms and GIF recording targets (M8)

- FR-36 **Move:** Drag existing text, arrows, or either blur mask.
  Recompute blur at its new location and restore the old area. Keep the
  original intact. Each completed gesture is one undo step.
- FR-37 **Rotate:** Rotate selected text or arrows around their center with
  an on-canvas control. Undo reverses rotation. Selection controls never
  appear in copied images.
- FR-38 **Recording outline:** Show a persistent, click-through outline on
  the recorded area while recording. Track window movement, exclude Grabit
  controls and the outline from recordings, and remove them on stop or error.
- FR-39 **GIF targets:** Offer region, window without shadow, and the full
  display under the pointer. Keep the existing GIF shortcut, stop controls,
  frame rate, size cap, duration, border, output, and editing behavior.

## 13. GIF timeline editing (M9)

- FR-40: Highlight the frames to remove in the accent color and identify which frames
  will meet after a middle cut. Delete Selection removes the range inclusively,
  joining the surrounding frames without gaps or changes to image pixels.
  Step through the join, repeat cuts, and undo one deletion at a time,
  restoring its selection.
  Export a separate GIF with the original timing of retained frames and loop
  settings. Esc or closing the window leaves the original file and clipboard untouched.

## 14. Interface style (M10)

- FR-41 **Native look:** Use standard macOS window chrome, controls and system
  colors around a neutral canvas. Highlight at most one action per window.
  Avoid gradients and decoration. Shared values live in `InterfaceStyle`.
- FR-42 **Editor toolbar:** The window toolbar holds icon tools
  (Arrow, Square Blur, Round Blur, Text), Undo, and Copy as the highlighted
  action. Icon-only controls have tooltips and
  accessibility labels. Command-Z undoes, Return copies and Esc closes.
- FR-43 **GIF editor:** Match the screenshot editor: Undo and a highlighted
  Export in the toolbar, with the frame controls and timeline below the canvas.
  Delete removes the selection, Command-Z undoes, Return exports and Esc closes.
- FR-44 **Floating controls:** The capture confirmation and Stop Recording share
  one translucent style and size to fit their content. The confirmation
  includes a small preview of the capture.
- FR-45 **Selection overlay:** Outline the selection in the accent color,
  outside the captured area. Show region dimensions in a rounded label and
  tint the highlighted window.
- FR-46 **Settings:** Use standard toolbar tabs in a window that fits each pane,
  with help text below its group and errors marked with an icon.

## 15. One screenshot window and previous screenshots (M11)

- FR-47 **One window:** Viewing and editing share one window. The tools are
  always available and there is no read-only mode.
- FR-48 **Previous screenshots:** Show recent screenshots as thumbnails along the
  bottom of the editor, oldest to newest, with the current one outlined. Hide the
  strip when there is only one. Click a thumbnail or press Left or Right to
  move. Keep edits and undo for each screenshot until the window closes. A new
  capture joins the strip without changing what is being edited. GIFs are not included.
- FR-49 **Storage:** Keep the last 10 by default (1–50 in Settings) in
  `~/Library/Application Support/<bundle identifier>/Screenshots`, readable only
  by the user, so they survive quitting and updating. Include captures sent only to
  the clipboard. Delete older ones after the next capture. Settings can clear
  them all after a confirmation; files in the save folder are never affected. If
  they can't be written, still deliver the capture and report the problem.

## 16. GIF selection handles (M12)

- FR-50 **Join handles:** Double-clicking a selection handle brings the other
  one to it, selecting only that frame and showing it in the preview.
- FR-51 **Move together:** While the handles are together, show a grip below them
  that moves both, by dragging or with the arrow keys. Each handle can still be
  dragged by itself to widen the selection.
  Show a focus ring only when a handle is reached with Tab, not after a click.

## 17. About (M13)

- FR-52 **About tab:** The last Settings tab shows the app icon, name, version and
  build number, read from the app bundle. Test builds are marked with `-test`. The version can be selected and copied.
  Links to the releases and source code open in the browser, so Grabit
  itself still makes no network requests (NFR-4).
