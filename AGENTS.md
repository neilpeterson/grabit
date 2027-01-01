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

The agent shell on this machine runs under Rosetta (x86_64), so prefix build
tools with `arch -arm64`. The scripts in `scripts/` handle this themselves.

```sh
arch -arm64 xcodegen generate
arch -arm64 xcodebuild -scheme Grabit -derivedDataPath build test
```

Add focused unit tests for pure logic (border rendering, filename formatting,
GIF encoding, settings). Capture and UI behavior is verified manually against
the acceptance criteria in SPEC.md §8.

## Running, releasing and installing

macOS ties Screen Recording access to an app's signature. A build signed any
other way sends the user into a System Settings loop, where the switch looks
on but has no effect. Every copy the user runs must therefore be signed with
the `Grabit Self-Signed` certificate, which the scripts do and check.

- **Never** open an app from `build/Build/Products`, run the Debug app for the
  user to test, or copy a build into `/Applications` by hand.
- **Never** reset Screen Recording permission or replace the certificate to
  work around a prompt. If a script reports a different identity, stop and
  tell the user.

| Task | Command |
|---|---|
| Let the user try a build | `scripts/try.sh` |
| Return to the installed app | `scripts/try.sh --done` |
| Publish a release and install it here | `scripts/release.sh 0.2.0` |
| Install the latest release | `scripts/install.sh` |
| Create and approve the certificate (once; the user runs it in Terminal) | `scripts/setup-signing.sh` |

`try.sh` replaces the running copy, so there is only ever one Grabit in the
menu bar. It doesn't change `/Applications`. Use it whenever the user asks to
try, test or see a change, and run `--done` when they finish.

`release.sh` publishes publicly, so run it only when the user asks for a
release. Merge first: it requires a clean `main` that matches GitHub. It tests,
builds, signs, publishes the GitHub release and tag, then installs that same
download. The version comes from the argument, so don't edit `project.yml`.
Releases are made on this Mac because the certificate's private key is only in
its keychain. Never export the key, commit it, or add it to GitHub secrets.

`--new-identity` is only for an intentional certificate change. The user then
has to approve Screen Recording once more, so confirm with them first. The old
entry can look switched on without applying, so they should remove Grabit from
the Screen Recording list with the minus button before approving it again.

## Workflow

- When behavior changes, update SPEC.md in the same change.
- Keep commits small and scoped to one milestone item (SPEC.md §9).
- Track progress in [TASKS.md](TASKS.md). Check off tasks as they are
  completed, and add new tasks there when scope changes.
