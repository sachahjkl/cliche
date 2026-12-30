# The macOS image editor

The resident app opens the shared editor for documents and workflow annotations on Apple Silicon with macOS 13 or later. Trame owns the AppKit windows, input, menus and Metal renderer.

Trame removes the LaunchServices process serial number before Cliche selects a startup command.
Finder uses the AppKit document callback.

The editor uses the resident app's loaded title bar preference. The default is a unified title bar.
Trame reserves space on the left for the native window controls. A separate title bar leaves the editor content below it.
The open and export controls stay in the wrapping toolbar.

Each real editor publishes its own File, Edit and View commands. The native menu follows the key window, the document state and the active shortcut bindings. AppKit supplies the standard window and editing items. Order command availability reads the cached selection bounds.

Trame calls the target editor between complete builds. The editor applies the input prefix first and checks the command against that document. A command can change the state seen by later input in the same poll. An accepted close retires the remaining commands. The editor stays alive until delivery ends.

AppKit can ask for commands before the first frame or while another editor is current.
Query and close the palette and the shortcut sheet in the application's view registry with the target editor's instances.
Menu queries must leave the current editor unchanged.

Offscreen photo tests open real editor hosts. Register the default preferences and shortcuts before the first host
starts watching them. Use an in-memory theme catalogue and leave the user's profile untouched.

Open a PNG, JPEG, WebP or BMP from Finder, pass an explicit path, use the native Open panel, or drop an image on an editor. The package associates these formats as an alternate editor so it does not displace the user's default.

The resident takes ownership of Finder batches from Trame. The standalone editor copies borrowed Finder paths.
Open paths after the frame. Finder has no drag data or pointer position. Keep Finder paths separate from drops and
pass each path to the worker without normalizing its Unicode spelling.

The empty editor takes the first file. If it already has a picture or a read in flight, open another editor so an incoming file cannot replace edits or a pending read. If the editor closes with a Finder request in its queue, open the file in a different window. Discard paths from the closing window's panel or drop queue. Accept copies only for drag and drop.

Enable the drop target when each editor opens, including offscreen editors. Offscreen tests use the same event path without registering an AppKit destination.
Hover checks for file data; the drop checks image extensions. Use the event's offer for both steps, including release on leave.
A leave or drop can arrive in the same poll as a later enter. Releasing the terminal offer keeps the later offer available.

Trame serves one window per CDP endpoint. The first editor owns the supplied port. The Finder check requests a second port through the first editor and verifies the second window's frame ID there. It reads the rendered pixels of a PNG and a BMP. The first connection stays open to check that the first document retains its edit.

Prepare the first server on the resident startup worker. The first editor submits it once to Trame after its host
opens. Readiness comes from Trame's status, since allocation and submission do not guarantee a listener.
Keep both endpoint hosts alive through shutdown, even if they are hidden. The Finder fixture picks the second port
after startup. Its explicit-port listener still uses the dedicated worker because Trame's async API reads the
environment. Drain that worker before detaching a submitted second endpoint.

Detach each server from its own live editor state on the interface thread after the last frame. Detach the prepared
first server even if no editor opened, submission failed or the listener is still starting. An exclusive shutdown
worker consumes both servers before stopping the chores.

Save writes to the configured default folder. Save As opens an AppKit sheet with the shared PNG, JPEG and WebP choices. AppKit confirms replacement. The worker preserves the spelling of the selected path. Export uses the canvas composition without selection handles or crop guides. For an unedited image, the worker copies the original straight RGBA, including RGB under transparent pixels.

Each editor allows one asynchronous panel attached to its own window. Trame gives the callback ownership of the result. Open retains only the paths it can queue. Save retains only the destination. The editor processes both after the frame, outside the AppKit callback. Closing the editor discards a pending panel before hiding the window, so a late answer cannot start work or use a freed editor.

While a panel is attached, the menu disables commands such as Open that require an available editor.
The dispatcher checks the same panel state before it accepts a command for the target editor.

Trame unregisters the panel owner when AppKit requests close. When the host takes back the close request, Trame registers a new owner identity. A reply from the old identity cannot affect the document.

After submission, a resident save owns its output pixels. The standalone PNG path used by offscreen fixtures defers close until its matching save releases the borrowed pixels. A failed export keeps the document available for a retry.

A composition readback does not change the toolbar's Save or Save As availability. Refuse a new action at dispatch
while an export owns the composition. An attached panel, a chosen destination or a pending standalone save still
blocks a second save.

The native paste task reads the pasteboard and decodes images away from the event pump. A closed document drops a late response. Only test clipboard data can reach an offscreen editor.
Closing an editor detaches its recent command choices. A task writes the detached choices. If submission fails, the app keeps the detached choices in its final storage batch.

Trame draws supported canvas batches directly with Metal. If a batch group needs CPU rasterization, Trame keeps the original draw order.
The editor reads, decodes and prepares each photo on the chores pool. It captures the renderer's blend space before submission.
The canvas and the export bind the same prepared texels without copying pixels.

The editor keeps the prepared texels for the life of the photo. The renderer holds its own reference, so a kept texture can disappear and bind again without another preparation. A blend space change discards the old preparation and schedules another from the original RGBA bytes. An export that needs the photo waits for this preparation.

Closing or replacing a photo cancels its pending result without waiting for the worker. A worker that prepares a different blend space owns a reference to the original RGBA bytes until it finishes. Cancelled or undeliverable results release their own references. A failed preparation does not install a texture or discard an already open document.

Metal export records the composition in offscreen tiles. Trame rasterizes the tiles on a worker. The editor polls until readback finishes, even if another window covers the editor. It releases unread tiles when the export ends. Joining the tiles does not run in the event pump.

Trame accepts the default annotation shadow in an export. It can refuse a group with more than one filter, a non-normal blend, a shadow sigma above 8 pixels, or a shadow offset above 64 pixels on either axis. The limits use output pixels and do not depend on canvas zoom.
The [print job](editor-print.md) keeps the edited image and its window alive through the macOS print dialog.

The same editor owns annotations, redaction, inserted pictures, picture transforms and their undo history on all platforms. A standalone document has no workflow to continue. A document opened by Annotate retains its Done and Cancel actions. File selection uses an AppKit sheet; the choice becomes an editor action after the callback returns.

Picture and filter tasks hold a reference to the immutable pixels they read. A new picture invalidates its old work; close releases the editor's references immediately. An old answer cannot modify a replacement document. The base image, transformed image, blur textures and inserted images use worker-prepared Metal texels. The renderer retains the texels when it records export, even if the editor releases its textures.

Export waits for the current pixels and required effects. A preview placeholder never passes as a finished redaction. If a transform, required texture or readback fails, keep the document and report the failure. Join Metal tiles on a worker for every export destination.
Cancel Export or Escape releases unread tiles and abandons a pending join. An accepted write belongs to the resident save queue.

The editor's standalone capture fixtures use separate list and capture requests. The list owns the names and stable IDs after the session closes. The interface shows one list entry at a time so each frame has a fixed amount of work. Capture uses the selected ID, even if display order changed. The resident app handles user capture commands and recording.

Each request opens and closes its own ScreenCaptureKit session on a worker. Open checks existing Screen Recording permission without prompting. Denied explains which permission is missing. Unsupported explains the macOS 14 requirement. Failed reports a retryable error. Gone clears the old selection and asks for a new list. File editing and export work without permission and on macOS 13.

The worker takes packed RGBA and uses the same Metal preparation as file loads. The empty editor accepts the result only if it still has no document or load in flight. Otherwise a separate editor opens. Capture does not replace a document, its annotations, or its pending save. File requests already waiting take priority over capture delivery.

Cancel and close invalidate the request before the editor can accept a result. The detached worker closes its session and releases its frame even if the answer is no longer wanted. A counted Trame link keeps delivery safe after the window closes. The window does not wait for ScreenCaptureKit. Tests inject display lists and frames and never open a real capture session.
