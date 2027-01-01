# cliche: intent

The history window is the capture desk. Separate new captures and recording from the actions on the current picture.
Use the same commands as the palette. Keep capture preferences first, with region and recording next to them.
Rounded controls distinguish actions from the rectangular pictures. The palette supplies all colours.
The light palette uses a deep orange so Trame can place light text on selected controls. A fixed text colour
would also override the contrast choice for other palettes.

cliche takes a screenshot or a screen recording, then runs it through a workflow that the person draws as a graph. This
folder records why the code has its shape: the purpose, the decisions, the refused alternatives. It is not the user's
documentation (`README.md` at the root) and not the map of the code (`docs/architecture.md`). The preferences are
[docs/configuration.md](../../docs/configuration.md).

## Overview

- Nix reads Trame directly from the store. Trame writes native libraries and Windows runtime files to the application’s
  `build/` directory. This keeps the toolkit read-only and lets Windows tests load WARP beside their executables.

- One process lives in the notification area. One interface thread draws every window. A worker does the capture, the
  encoding, the disk and the network, and posts its results back.
- A capture is one state machine (`src/flow.fm`). It ends when the picture goes to a run of its workflow.
- A run is a `flowgraph.Run` of the toolkit (`src/workflow_run.fm`). Each node waits for its inputs and for its action
  input ("when"). An action output ("done", "cancelled", "failed", "yes", "no") fires when its node ends that way.
- Each picture that goes to the editor opens an editor window of its own. Done or Cancel ends that run's branch only.

## Subtleties

- Nothing slow runs on the interface thread: not a `stat`, not a small read.
- Run file fixtures on a worker. An offscreen frame marks its thread as an interface thread until the thread ends.
- Settings footers read the shortcut service's prepared status and can copy command text during the frame.
  The main window dispatches requests that can block after the frame.
- What another program can use goes to the toolkit (`ext/trame`), generic. cliche keeps its own words and layout.
- A new port of a node goes after the old ones. The links of a saved workflow name ports by their index.

Keep the release commit and annotated tag local until the commit passes the master checks.
The tag starts publication only when GitHub verifies its signature and it points to the build commit.
Use the tested Apple Silicon image from that exact master push, so the public DMG is the one CI installed.
Build the signing tool from the verified release commit and its Trame submodule before giving the signing action the key.
Publish all three platforms and their signed update manifests together. An existing release or draft stops publication for that tag.
Manual builds on master run their own checks without publishing. The Linux package uses Debian for its glibc baseline.

On macOS, injected capture and print fixtures exercise the resident and editor without asking for system access.

If the cumulative source suite exits before its summary, rerun the same executable under LLDB in a fresh private
profile. Keep the original result. Capture a stack for both an exit call and a fatal signal.

Finder opens two documents in one private debug instance. A secondary launch checks that the resident answers over IPC.
Capture the second editor while its endpoint is still open.
The installed release bundle gets a separate History window test. Wait until History has loaded before checking the
window in WindowServer and asking the resident to quit. This test captures only its own window.
Both screenshots and the tested disk image are required CI outputs.

The Pages deployment waits for the build job to finish. GitHub can omit a new archive from the list during the upload job.
A separate job deploys the verified archive.

The site takes its download version from the changelog. Packaging can still be in progress when master changes.
Keep the current site until Trame verifies all three downloads.
On macOS, the release DMG and its SHA-256 file must agree with the release metadata.
Use Trame's update worker to replace the installed app bundle. Keep the current process until the person chooses to restart.
Use the resident quit flow so an editor can cancel the restart.
On all platforms, keep the executable path in the startup state and use it after releasing the instance.
On Linux, replacing the executable can make `/proc/self/exe` name an unlinked file.
The app has a local signature. Explain the first launch warning before users install it.
Keep the download links in the HTML. A desktop hint can add a shortcut, but every file must remain reachable
without JavaScript. Let mobile and unknown browsers choose instead of guessing their operating system.
Keep Apple's explanation next to the first-launch warning. The signature does not establish notarization.
After a release, rebuild from the current master so a delayed notification cannot restore an older page.

## Mac installation

Keep the film strip in the Cliché repository. The image contains the product name and installation text.
Trame supplies the Finder layout. Keep the artwork outside the signed application.

## Trial

The resident can run without a history window. Its preferences worker checks the licence before the first window opens.
Only a confirmed missing licence starts the seven-day trial. A pending activation or a read error leaves the trial untouched.
The Licence page reuses the same store options and trial record. Only the page schedules further checks.
Capture commands, temporary runs and screenshots skip the startup check. Expiry never blocks a save or shutdown.

## File Index

- [features/darwin-resident.md](features/darwin-resident.md): the capture desk, application menus, Finder and instance ownership on macOS
- [features/darwin-capture.md](features/darwin-capture.md): capture permissions, recording controls and partial recordings on macOS
- [features/darwin-editor.md](features/darwin-editor.md): image editing, export and display selection on macOS
- [features/clipboard-publication.md](features/clipboard-publication.md): worker preparation, confirmation and window ownership on macOS
- [features/editor-print.md](features/editor-print.md): edited pixels, native print dialog and window lifetime
- [features/worker-results.md](features/worker-results.md): bounded jobs, result ownership and shutdown
- [features/workflow-admission.md](features/workflow-admission.md): workflow writes, retries and uploader mutations
- [features/history-admission.md](features/history-admission.md): history changes and thumbnail requests under load
- [features/image-admission.md](features/image-admission.md): ownership of accepted and refused editor images
- [infrastructure/https.md](infrastructure/https.md): why HTTPS uploads depend on Trame's Formula version

- [features/auto-capture.md](features/auto-capture.md): a capture every N seconds; a thread that posts the capture's
  command to the inbox, woken to stop
- [features/debug-panel.md](features/debug-panel.md): cliche's state machines and the overlay's settings in the
  toolkit's debug window; one panel in the main window, nothing read of the worker, settings tried and not saved
- [features/device-rest.md](features/device-rest.md): releasing the graphics device and VRAM while hidden in the
  notification area, waking during capture, and re-uploading every texture owner after rest or device loss
- [features/editor-bars.md](features/editor-bars.md): the editor's two bars, tools above and actions under; why nothing
  folds away
- [features/history-selection.md](features/history-selection.md): the history's selection, the toolkit's, one for the
  grid and the list; what acts on several entries, what on the cursor's
- [features/palette.md](features/palette.md): the command palettes, the toolkit's, fed by cliche's sources (`@` the
  captures, `#` the workflows, the add palette as a chooser)
- [features/region-overlay.md](features/region-overlay.md): the region's overlay, one window per output and one
  selection over the whole desktop; a drag across outputs; new windows opened before the old ones close
- [features/ruler.md](features/ruler.md): the ruler, a source as the colour picker is; the overlay's third mode; what
  the length and the angle measure
- [features/scrolling-capture.md](features/scrolling-capture.md): one tall picture of a page that scrolls; the run's
  state machine, the worker's settle, the wheel on the interface thread, the retry at half the step, the pointer
- [features/share-url.md](features/share-url.md): the Share URL step, the Shorten URL request with nothing read back;
  an uploader's uses
- [features/tool-bars.md](features/tool-bars.md): every row of tools is the toolkit's bar; which wraps, which folds
  into its "…" menu, and why the history's choices are controls
- [features/title-bar.md](features/title-bar.md): cliche's own title bar on its normal windows, the system's as a
  setting; which windows have one
- [features/views.md](features/views.md): the dialogs and the preview as trame's views; several windows owning
  views, an editor's instances, where each view opens
