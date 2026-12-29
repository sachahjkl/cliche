# Development on macOS

Cliche's foreground image editor targets Apple Silicon and macOS 13 or later.
Use the Formula compiler pinned by the Trame checkout. Install Apple Command Line Tools and Rust with the `aarch64-apple-darwin` target.
Use the Trame checkout at `ext/trame`, or point `TRAME` at a compatible checkout.

From the project root, build the tool and application:

```sh
mkdir -p build
formula build tools/clichetool --target darwin --emit obj \
  --collection trame=ext/trame/src --collection vendor=ext/trame/vendor \
  -o build/clichetool.o
clang -arch arm64 -mmacosx-version-min=13.0 build/clichetool.o \
  -framework AppKit -framework CoreFoundation -framework CoreGraphics -framework CoreText \
  -framework Foundation -framework Metal -framework QuartzCore -lobjc -o build/clichetool
./build/clichetool build
./build/cliche --version
```

`clichetool build` uses Trame's Darwin plan to build the native archive and link the application against the SDK frameworks.
From another system, `clichetool check` includes Trame's Darwin source check.

## Validate the image path

Run `FORMULA_TEST_FILTER=foreground_editor_ ./build/clichetool test foreground_editor_` to test decoding and saving a synthetic PNG.
On an isolated macOS runner, give `./build/cliche --open <file>` a generated PNG, JPEG, WebP or BMP.
Verify that the image displays and that zoom works. Use **Open** to choose a second fixture.
Use **Save PNG** to choose a new file in an isolated folder. Decode it and compare its dimensions and RGBA pixels with the source.
Choose the same path again. Check that the native panel asks before replacing it.
Cancel each panel and check that the editor stays available. Close the last window to exit.
Run `./build/cliche --region` and check for the unavailable message and a nonzero exit status.

Desktop capture and recording are unavailable. Cliche does not request Screen Recording permission.
Save exports a PNG. Trame uses Metal readback for annotated images.
History, capture workflows and background startup are unavailable on macOS.
