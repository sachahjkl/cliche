# Development on macOS

Cliche runs on Apple Silicon with macOS 13 or later. The editor and capture desk work without Screen Recording access.
ScreenCaptureKit capture requires macOS 14 or later and existing Screen Recording access.

Use the Formula compiler pinned by the Trame checkout at `ext/trame`. Install Apple Command Line Tools and Rust with the
`aarch64-apple-darwin` target. From the project root, build the tool and a debug application:

```sh
export TRAME="$PWD/ext/trame"
mkdir -p build
formula build tools/clichetool --target darwin --emit obj \
  --collection "trame=$TRAME/src" --collection "vendor=$TRAME/vendor" \
  -o build/clichetool.o
clang -arch arm64 -mmacosx-version-min=13.0 build/clichetool.o \
  -framework AppKit -framework CoreFoundation -framework CoreGraphics -framework Network \
  -framework QuartzCore -lobjc -o build/clichetool
./build/clichetool build debug
codesign --verify --strict build/cliche
./build/cliche --version
```

Trame's Darwin build plan links the application with its native archive and the SDK frameworks.
From Linux or Windows, `clichetool check` includes the Darwin source check.

## Automated checks

Run `./build/clichetool test` with `FORMULA_TEST_FILTER` and `FORMULA_TEST_TRAP` unset.
The tests exercise the common resident and editor. They cover history, IPC, bounded work admission, cancellation,
workflow shutdown, manual scrolling and recording state. Capture and print tests inject their inputs.
They do not request Screen Recording access, open native panels or send jobs to a printer.
The editor tests use offscreen Metal for export and compare decoded PNG pixels.

The Apple Silicon workflow runs on a disposable macOS 26 runner. It checks the signed debug executable's version with
a LaunchServices process token. The pinned Trame package action runs two separate desktop checks:

1. Finder opens a PNG in a private debug bundle. A secondary launch checks `--status` over the resident's IPC transport.
   The test annotates the PNG, then opens a BMP with a decomposed name in the running instance.
   The two editor targets must stay independent. The test saves the second editor's pixels to
   `build/macos/finder.png` before closing its connection.
2. Trame rebuilds a release executable, then creates, signs and mounts the disk image. It installs the app in a temporary
   Applications folder. The installed app answers `--version` and opens History with `--history`. Trame checks the
   visible window with WindowServer, saves `build/macos/window.png` and requests a normal quit with exit status zero.

CI requires both PNGs and `build/macos/Cliche.dmg`. Neither desktop check starts a screen capture.
The [latest release](https://github.com/sachahjkl/cliche/releases/latest) provides the versioned DMG and SHA-256 checksum. See the [README](../README.md) for first launch.

## Publish a release

1. Start on a clean `master`. Configure Git to sign commits and tags in this clone (`commit.gpgSign` and `tag.gpgSign`).
2. Run `./build/clichetool ship patch`. This prepares the signed release commit and annotated tag locally.
   Verify both signatures with `git verify-commit HEAD` and `git verify-tag vX.Y.Z`.
3. Push only the branch: `git -c push.followTags=false push origin master`.
4. Wait for CI, Apple Silicon, Formula formatting and Pages to succeed for that exact commit on `master`.
   Pages can defer deployment until the downloads exist.
5. Use the version printed by `clichetool ship`. Push only the verified tag:
   `git -c push.followTags=false push origin refs/tags/vX.Y.Z`.

The release job publishes the tested Apple Silicon DMG and its checksum with `update-macos-arm64.json` and
`update-macos-arm64.json.sig`. It publishes them with the Linux and Windows files in one release.

## Manual checks with existing access

Use a disposable macOS account with Screen Recording access already granted. Starting Cliche or adding it to
Login Items does not start capture or request access. If the account has no existing access, skip the live capture checks.

- Check ScreenCaptureKit for a region, a display, a window, all displays and the last region. Check mixed display scales.
- Scroll a page by hand. Use Finish to send the result to the region workflow. Repeat and use Cancel to keep no image.
- Record MP4 and GIF from the selected display. Confirm with Record. Check that the controls stay outside the frames.
  Check Stop, Cancel and Quit. If the approved display or its geometry changes, the source must not switch.
  A selection across displays records only the part on the display with the largest intersection. Recordings have no audio.
- From Finder, open a second file while one editor has edits. Verify that native Open, Save As and Print can be cancelled.
  Close History and reopen it from the Dock. Quit through the application menu.

Synthetic tests do not establish that real ScreenCaptureKit streams, hardware encoding or system permission changes work.
