<p align="center"><img src="assets/logo_128.png" alt="" width="96"></p>

<h1 align="center">cliche</h1>

<p align="center">Screenshots and screen recorder</p>

cliche lives in the notification area. A shortcut takes a picture at once: a region drawn on the frozen screen (the
window under the pointer is framed for you), the screen under the pointer, or the window in front. The picture then runs
through its workflow.

A workflow is what happens after a capture, drawn as a graph that you edit: steps linked one to the next, with branches.
The picture can be resized, cropped, rotated, padded, given a border, rounded corners, a shadow or a coloured background,
a watermark, a change of colour (grayscale, brightness, saturation, hue, sepia...), a blur or a mosaic; a Condition sends
it one way or another (by its size, its source). At the end of each branch it is copied, saved, uploaded (its address
copied), read as a QR code or as text, or kept in the history. By default a region opens in the editor, then is copied
and saved when you press Done (Cancel keeps nothing); the screen, the window and all the screens are copied and saved,
`cliche --qr` copies the text of a QR code, and `cliche --ocr` the text of a region. Each capture's shortcut runs one
workflow: choose which in the main window's Workflows (Ctrl+Shift+W).

Uploads go to a built-in host or to any ShareX uploader (`.sxcu`).

`cliche --record` records a region as an MP4 video, `cliche --record-gif` as a GIF. Once the region is chosen, a frame
shows around it and a bar under it: nothing is recorded until you press Record. The bar then shows the time, Stop, and
Cancel, which deletes the recording. On macOS, click Record to confirm and use Stop to finish.
A selection across displays records only the part on the display with the largest intersection.
On Linux and Windows, the same command can start and stop recording. The icon turns red while recording.

`cliche --edit` opens a region in the editor (the Annotate step of its workflow): arrows, boxes, text, step numbers, a
pixelated part, red with a shadow by default; each one stays movable until Done, and the workflow goes on. Cancel stops
that branch of the workflow; a step linked to the editor's "cancelled" runs then instead. Every step that copies, saves,
uploads or notifies has a "done" too, and Upload a "failed": a step linked to it waits for that end (ask once the file is
saved, save a copy when the upload failed).
`cliche --history` shows the captures kept, as a grid or a list.

## Use

    cliche                      start Cliche (opens History on macOS)
    cliche --region             choose a rectangle, a window or a screen on the frozen desktop
    cliche --screen             capture the screen under the pointer
    cliche --window             capture the window in front
    cliche --all-screens        capture every screen in one picture
    cliche --last-region        capture the last region chosen again, with no overlay
    cliche --color              pick a colour on the screen: a click copies #rrggbb (Shift: rgb(r, g, b))
    cliche --ruler              measure a line's length and angle on the frozen screen
    cliche --auto-capture       capture every few seconds; again: stop
    cliche --scrolling-capture  one tall picture of a page that scrolls; again: cancel
    cliche --qr                 read the QR code in a region
    cliche --ocr                read the text in a region (Tesseract on Linux)
    cliche --record             choose a region to record as an MP4 video
    cliche --record-gif         choose a region to record as an animated GIF
    cliche --edit               capture a region and open it in the editor
    cliche --history            open the main window: the captures kept
    cliche --workflows          open the main window on the workflows
    cliche --settings           open the main window on the settings
    cliche --quit               end the running cliche

Shortcuts work in every program, and the icon's menu shows them. Defaults on Linux and Windows include:

    Print Screen                the whole screen under the pointer
    Ctrl+Print Screen           a region (a rectangle, a window or a screen)
    Shift+Print Screen          record a region as a video
    Ctrl+Shift+Print Screen     record a region as a GIF
    Alt+Print Screen            the window in front
    Ctrl+Alt+T                  read the text in a region
    Ctrl+Alt+Q                  read a QR code
    Ctrl+Alt+R                  the last region again
    Ctrl+Alt+C                  pick a colour on the screen

On macOS, choose Settings > Shortcuts to see the defaults. For example, Control-Shift-2 takes a region.
Change shortcuts in Settings. A workflow can have a shortcut of its own: its Capture step sets the keys, what they
capture (a region, the screen, the window in front, all the screens, the last region), a delay with a countdown, and
whether the pointer is in the picture (Wayland and Windows draw it; the screenshot portal and X11 cannot). The settings'
Shortcuts page lists every workflow's keys. On Linux the desktop portal gives them to cliche
(KDE, GNOME, Hyprland, ShojiWM's desktop); where it gives none, bind a key to `cliche --region` in the compositor.

In a region: drag a rectangle, it is taken when you release the button. A click takes the window under the pointer.
Escape gives up. With "Take the rectangle on release" off, the rectangle stays: drag its corners and edges to resize it,
its inside to move it; arrows move it a pixel (Ctrl: ten), Shift with arrows resize it; Enter or a double click inside
takes it.

The colour picker (`cliche --color`) shows the frozen screen with a magnifier: a click copies the colour under the
pointer as `#rrggbb`, Shift and a click as `rgb(r, g, b)`; the arrows move the pixel read, Enter takes it.

The ruler (`cliche --ruler`, the icon's menu, the command palette) shows the frozen screen: a drag draws a line, and its
length in pixels and its angle show beside it. Shift holds the line to a multiple of 45°. Escape ends it; nothing is
captured.

The auto capture (the icon's menu, `cliche --auto-capture`) captures the screen every 60 seconds until you stop it in the
same menu. The settings' Capture page sets the interval and what it takes (the screen, the window in front, all the
screens or the last region); each capture runs the workflow of that capture.

The scrolling capture (the icon's menu, `cliche --scrolling-capture`, the command palette) takes one tall picture of a
page that scrolls. Choose the page as a region: a rectangle, or a click on its window. Cliche turns the mouse wheel over
it a few notches at a time and joins the screens until the page ends, or until 50 screens. On Windows it moves the
pointer over the page and Escape cancels; on X11 keep the pointer over the page. Wayland lets no program turn another
program's wheel: there it says so. The picture runs the region's workflow. The settings' Capture page sets the step,
the most screens, how long to wait for the page to settle, and the width of the scroll bar at the right edge, which
is not compared between two screens.

On macOS, scroll the page yourself. Choose Finish in the status menu or run `cliche --scrolling-capture-finish`.
Choose Cancel to discard the result.

The main window shows the captures kept, as a grid or a list, with a preview you can widen. Its gear (or Ctrl+,) shows
the settings in its place, and its graph button (Ctrl+Shift+W) the workflows; Escape goes back. Ctrl+K opens the command
palette, F1 lists the keys.

In the workflows: a right click on the graph, Shift+A, or a link dropped on nothing adds a step (type to find it); drag
from a port to another to link them; Delete removes what is selected; Ctrl+Z undoes. The inspector on the right sets the
step selected, or the captures that run the workflow. "Run on the last capture" runs the workflow on the newest picture
of the history with nothing copied, saved or sent: each step shows what it made. The workflows are kept in
`workflows.json` in cliche's configuration folder.

## Documentation

- [Configuration](docs/configuration.md): every preference.
- [Architecture](docs/architecture.md): the resident process, its threads, the capture flow, the workflows and the editor.
- [Development on macOS](docs/development.md): build, package and verify the Apple Silicon application.
- [ShareX parity](docs/sharex.md): what each ShareX feature does here, and the gaps.
- [Intent](src/md/README.md): why the code has its shape, the decisions and the refused alternatives.

## Build

    ./build.sh            (Linux, in `nix develop`)
    build.bat             (Windows)

`./build/clichetool help` lists every step. See [AGENTS.md](AGENTS.md).

**Mac (Apple Silicon, macOS 13 or later):** Download the DMG and its `.sha256` file from the [latest release](https://github.com/sachahjkl/cliche/releases/latest).
In Terminal, run `shasum -a 256` followed by the DMG path. Compare the result with the hash in the `.sha256` file.
If the checksum matches, open the DMG and drag Cliche to Applications. To update, replace the existing app.
The app has an ad hoc signature. Apple has not notarized it. macOS can block the first launch.

The capture desk and Finder editor run on macOS 13 or later. Capture requires macOS 14 or later and
existing Screen Recording access. Cliche does not request access at startup. If macOS denies access, open Screen & System Audio Recording settings from History or the editor.
Enable Cliche. If it is missing, click + and select the installed app. You can also try dragging its icon into the list.
Add Cliche to Login Items in System
Settings if you want it to start when you log in.

## Licence

MIT. See [LICENSE](LICENSE).
