# Grabit — Tasks

Task breakdown for the milestones in [SPEC.md](SPEC.md) §9. FR and NFR
references point to SPEC.md. Check off each task as it is completed.

## M0 — Environment setup

- [x] Install Xcode (installed: Xcode 27.3)
- [x] Work around Rosetta: the Copilot app and runtime are Intel-only, so prefix build tools with `arch -arm64`
- [x] Confirm `xcodebuild -version` and `swift --version` work
- [x] Install XcodeGen (`brew install xcodegen`)

## M1 — Skeleton, full-screen capture, border, output

### Project skeleton
- [x] Create the Xcode project `Grabit` (bundle ID `com.neilpeterson.grabit`, macOS 14 target, universal build) via `project.yml`
- [x] Create the `GrabitTests` unit test target
- [x] Create the folder layout from SPEC §7
- [x] Set `LSUIElement = YES` so there is no Dock icon (FR-1)
- [x] Configure entitlements: App Sandbox off (simpler for global hotkeys and file saving), hardened runtime on (Release)

### Menu bar shell
- [x] `MenuBarController` with an `NSStatusItem` and icon
- [x] Menu items: Capture Full Screen, Quit (other items added in later milestones) (FR-2)

### Permissions
- [x] Separate Debug and Release bundle IDs so macOS can distinguish their Screen Recording permissions
- [x] Let ScreenCaptureKit request access on the first capture, without a separate Core Graphics preflight
- [x] `PermissionManager`: show Settings guidance only for a ScreenCaptureKit permission denial
- [x] Show access guidance in the menu without covering the macOS permission prompt (FR-5)
- [x] Handle denied access without crashing or hanging (FR-6)

### Full-screen capture
- [x] `ScreenCapturer`: capture the display under the mouse pointer with `SCScreenshotManager` (FR-9)
- [x] Capture at native pixel resolution (FR-11)
- [x] Exclude Grabit's own windows from the capture (FR-12)
- [x] `CaptureCoordinator` running the pipeline: trigger → capture → border → output

### Border
- [x] `BorderRenderer`: pure `CGImage → CGImage`, draws the border outside the image (FR-20)
- [x] Support border width and color parameters (defaults: 1 px, black)
- [x] Unit tests: output size grows by 2 × width, edge pixels are the border color, inner pixels are unchanged

### Output
- [x] `ClipboardWriter`: put the PNG on the pasteboard (FR-21)
- [x] `FileWriter`: save the PNG to `~/Pictures/Grabit`, creating the folder if needed (FR-22)
- [x] `FilenameFormatter`: `Grabit yyyy-MM-dd 'at' HH.mm.ss.png`, with a ` (n)` suffix on collisions (FR-23)
- [x] Unit tests for `FilenameFormatter`, including collisions
- [x] Hard-code the output action to Both for now (made configurable in M3)
- [x] Confirmation sound after a capture (FR-25)
- [x] Surface write errors to the user (NFR-5)

### M1 check
- [x] Unit tests pass; Release build is universal (arm64 + x86_64); idle footprint 18 MB, 0% CPU
- [ ] Manual: full-screen capture produces a bordered PNG on the clipboard and on disk, on Retina and non-Retina displays

## M2 — Region, window, and delayed capture

### Region capture (FR-7)
- [x] `SelectionOverlay`: dimmed borderless window on every display
- [x] Drag to select, with a crosshair and live pixel dimensions
- [x] Esc cancels; releasing the mouse captures
- [x] Limit the selection to a single display
- [x] Convert from points to pixels correctly on mixed-scale setups (NFR-3)
- [x] Capture the selected rectangle with ScreenCaptureKit

### Window capture (FR-8)
- [x] `WindowPicker`: highlight the window under the pointer, using `SCShareableContent`
- [x] Follow rounded window corners without changing square corners or other capture modes (FR-8, FR-20)
- [x] Click to capture that window without its drop shadow
- [x] Esc cancels

### Delayed capture (FR-10)
- [x] `DelayTimer` with 3, 5, and 10 second options
- [x] Countdown shown in the menu bar (cleared before capture)
- [x] The countdown can be cancelled
- [x] Delayed Capture ▸ submenu, which picks a delay and then a capture mode

### Menu
- [x] Add Capture Region, Capture Window, and Delayed Capture ▸ to the menu (FR-2)

### M2 check
- [ ] Region and window captures have the correct size (captured size + 2 px) and a border
- [ ] Works with multiple displays

## M3 — Hotkeys and settings

### Global hotkeys (FR-26, FR-27)
- [x] `HotkeyManager` using Carbon `RegisterEventHotKey`
- [x] Register ⌃⌥⌘3 / 4 / 5 and store the GIF shortcut (⌃⌥⌘6) for M4
- [x] Show the current hotkey next to each menu item (FR-3)
- [x] Key recorder control to change hotkeys
- [x] Detect conflicts and tell the user about them

### Settings
- [x] `SettingsStore` backed by `UserDefaults`, with defaults from SPEC
- [x] SwiftUI Settings window with tabs: General, Capture, Border, Output, GIF (controls in M4), Hotkeys
- [x] Border: enabled, width (1–10 px), color
- [x] Output: action (Clipboard / File / Both) (FR-24), save folder picker, filename pattern
- [x] General: sounds on/off, confirmation HUD on/off (FR-25)
- [x] General: apply System, Light, or Dark immediately and persist the choice across launches (FR-31)
- [x] Verify older settings default to System and retain existing preferences (FR-31)
- [x] Capture: default delay
- [x] Add Settings… to the menu
- [x] Unit tests for `SettingsStore` defaults and persistence

### M3 check
- [ ] Hotkeys work while another app is focused
- [x] Verify live border and destination changes without restarting the app

## M4 — GIF recording

- [x] Activate the configured GIF start/stop shortcut (default ⌃⌥⌘6)
- [x] `GIFRecorder`: capture frames of the selected region with `SCStream` (FR-13)
- [x] Reuse `SelectionOverlay` to pick the region
- [x] `RecordingHUD`: menu bar indicator plus a floating Stop button, excluded from capture (FR-14)
- [x] Stop with the GIF hotkey, Esc, or the Stop button
- [x] Frame rate setting (default 10 fps, max 30) (FR-15)
- [x] Maximum duration with auto-stop (default 30 s) (FR-16)
- [x] Downscale so the longest side is at most N px (default 1280) (FR-17)
- [x] Apply `BorderRenderer` to every frame (FR-19)
- [x] `GIFEncoder` using ImageIO defaults, looping forever (FR-18, FR-19a)
- [x] Output: save the `.gif` and put it on the clipboard as a file URL plus GIF data (FR-21, FR-22)
- [x] Add the GIF settings to the Settings window
- [x] Add Record GIF to the menu
- [x] Unit tests for `GIFEncoder`: frame count, loop flag, frame size

### M4 check
- [x] GIF recording confirmed by user; synthetic 5 s test at 10 fps verifies 50 bordered frames and looping
- [ ] The GIF pastes correctly into Slack and Notes

## M5 — Polish and distribution

- [x] Launch at login with `SMAppService` (FR-4)
- [ ] Verify opt-in launch after a real logout/login from Applications
- [x] Confirmation HUD after a capture (FR-25, implemented in M3)
- [x] Initial orange app icon (superseded in M7) and menu bar template icon
- [x] Check idle memory and CPU (NFR-1): Release footprint 14 MB, 0.0% CPU
- [x] Check app bundle size (NFR-2): 2.0 MB universal Release
- [x] Review network use (NFR-4): no networking code or open Internet sockets observed at idle
- [x] Review error handling (NFR-5), including partial output and login item failures
- [ ] Run through every acceptance criterion in SPEC §8
- [x] Configure optional persistent Release signing and packaging script
- [x] Sign personal builds with Apple Development and document the local update workflow in AGENTS.md
- [x] Install and relaunch the themed build from Applications with the same signing identity
- [x] Decide against Developer ID and notarization: no paid Apple membership
- [x] Use one self-signed certificate for test builds, releases and installs
- [x] Scripts to try a build, publish a release and install it
- [x] Packaged local universal ZIP (`build/Grabit-local.zip`)
- [x] Run tests on GitHub for pull requests and `main`
- [x] Publish the first GitHub release, `v0.1.0`
- [x] Verify Screen Recording access carries over from one release to the next
- [x] Update README with install and usage instructions

## M6 — Screenshot viewing and editing

- [x] View the latest screenshot from the confirmation or menu and switch to Edit in place (FR-28)
- [x] Preserve immediate capture output; offer Edit on the HUD and Edit Last Screenshot in the menu (FR-28)
- [x] Draw arrows and blur rectangles at original pixel resolution with Undo (FR-29)
- [x] Copy the edited PNG or cancel without overwriting the original file (FR-30)
- [x] Check scaled drag coordinates, blur boundaries, undo, and clipboard output
- [x] Verify View ignores drawing gestures and switches to Edit without changing the clipboard

## M7 — GIF cuts, white app icon, blur masks, and text

- [x] Select a frame range with a slider and cut it from an animated GIF (FR-32)
- [x] [Compare icon options](docs/icon-preview.png) and apply the white design with fine black line art at all app icon sizes (FR-33)
- [x] Add Square and Round blur masks, not standalone drawing tools (FR-34)
- [x] Add text placement, undo, and flattened text output to the screenshot editor (FR-35)

## M8 — Annotation transforms and GIF recording targets

- [x] Drag text, arrows, and both blur masks to reposition them; undo moves (FR-36)
- [x] Rotate text and arrows with an on-canvas control and undo rotation (FR-37)
- [x] Show a live, click-through outline of the recording target, excluded from output (FR-38)
- [x] Record a window or full display as a GIF alongside region recording (FR-39)
- [ ] Manual: record each target on a Mac and check the saved GIF for framing and absence of recording controls

## M9 — GIF timeline editing

- [x] Delete the highlighted frame range, join both ends and step through the join (FR-40)
- [x] Repeat cuts, undo individual deletions with selection restored, and export a separate GIF (FR-40)

## M10 — Interface style

- [x] Shared window styling and toolbar items in `InterfaceStyle` (FR-41)
- [x] Native toolbar for the screenshot viewer and editor (FR-42)
- [ ] Manual: check the editor toolbar on macOS 14 or 15, where Copy uses a fallback button
- [x] GIF editor toolbar and timeline, including a working Delete key (FR-43)
- [x] Shared style for the capture confirmation and Stop Recording (FR-44)
- [x] Selection overlay outline, size label and window tint (FR-45)
- [x] Settings as toolbar tabs (FR-46)
- [ ] Manual: check window selection, GIF recording and the confirmation in real use

## M11 — One screenshot window and previous screenshots

- [x] Combine the viewer and editor, with one Edit button and menu item (FR-47)
- [x] Browse previous screenshots with thumbnails or the arrow keys, keeping edits (FR-48)
- [x] Keep the last 10 on disk, with a limit and Clear in Settings (FR-49)
- [x] Manual: check browsing with real captures
- [ ] Manual: check previous screenshots are still there after quitting and updating

## M12 — GIF selection handles

- [x] Double-click a handle to bring both together (FR-50)
- [x] Move joined handles as a unit with a grip or the arrow keys (FR-51)
- [ ] Manual: check both with a real recording

## M13 — About

- [x] About tab in Settings with the version and project links (FR-52)
