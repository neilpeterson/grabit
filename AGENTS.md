# AGENTS.md

Guidance for AI coding agents working in this repository.

## Project

Grabit is a lightweight, native macOS menu bar screen capture tool (a small
Snagit-style clone). Before implementing anything, read [SPEC.md](SPEC.md). It
is the source of truth for scope. Do not add features that are listed as
non-goals unless the spec is updated first.

## Tech stack

- Swift 5.9+, SwiftUI (settings and menus), AppKit (overlays and windows).
- ScreenCaptureKit for capture; ImageIO for PNG and GIF encoding.
- Minimum target: macOS 14 Sonoma.
- No third-party dependencies without explicit approval.

## Conventions

- Keep the layout in SPEC.md §7 (`App/`, `Capture/`, `Recording/`,
  `Processing/`, `Output/`, `Hotkeys/`, `Settings/`, `Permissions/`).
- Keep image processing (for example `BorderRenderer`) pure and free of UI
  code so it can be unit tested.
- Work in pixels, not points, for anything that touches output images. Always
  account for `backingScaleFactor`.
- Grabit's own windows (overlays, HUDs) must be excluded from captures.
- Use Swift concurrency (`async`/`await`) for ScreenCaptureKit calls. Keep UI
  work on `@MainActor`.
- Persist settings through a single `SettingsStore` backed by `UserDefaults`.
- Surface errors to the user. Never swallow them silently.
- Comment only code that is non-obvious.

## Build and test

The Xcode project is generated from `project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
`Grabit.xcodeproj` is not committed. Edit `project.yml`, never the generated
project, and regenerate after adding, moving, or removing files.

The agent shell on this machine runs under Rosetta (x86_64), so prefix every
build tool with `arch -arm64`:

```sh
arch -arm64 xcodegen generate
arch -arm64 xcodebuild -scheme Grabit -derivedDataPath build test
arch -arm64 xcodebuild -scheme Grabit -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build   # universal
```

Use `arch -arm64 /bin/bash scripts/package.sh` for a local universal ZIP.
Release reads optional, ignored `Signing.local.xcconfig`; see README.md.
Without a signing identity, ad-hoc rebuilds may prompt again for Screen
Recording access. Never submit to Apple without explicit authorization.

Add focused unit tests for pure logic (border rendering, filename formatting,
GIF encoding, settings). Capture and UI behavior is verified manually against
the acceptance criteria in SPEC.md §8.

## Updating the installed app

Grabit does not auto-update. When asked to "build and install the update on
this Mac", use this workflow. Ordinary builds must not replace the installed
app. No GitHub release or notarization is needed for a personal update.

1. Regenerate the project and run the tests above. If they pass, run
   `arch -arm64 /bin/bash scripts/package.sh` to create `build/Grabit-local.zip`.
2. Extract the ZIP to a temporary directory. Verify the app with
   `codesign --verify --strict --deep` and compare `codesign -dv --verbose=4`
   for the extracted and installed apps. Use the same Apple Development
   identity via `Signing.local.xcconfig`. Stop before replacing the app if
   signing changed or fell back to ad-hoc.
3. Quit Grabit, replace `/Applications/Grabit.app` with the verified copy,
   then run `open /Applications/Grabit.app`. Confirm the running executable
   is under `/Applications`, not a build or extraction directory.

Preserve user settings and do not reset Screen Recording permission during
updates. Each Mac needs initial approval, which should carry over with the
same signing identity. Reuse the same ZIP to update other personal Macs.

## Workflow

- When behavior changes, update SPEC.md in the same change.
- Keep commits small and scoped to one milestone item (SPEC.md §9).
- Track progress in [TASKS.md](TASKS.md). Check off tasks as they are
  completed, and add new tasks there when scope changes.
