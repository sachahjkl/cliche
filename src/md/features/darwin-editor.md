# The macOS image editor

The first macOS entry point is a foreground image editor for Apple Silicon on macOS 13 or later. It does not start the resident capture process. Trame owns the AppKit window, input, menus and Metal renderer.

Trame removes the LaunchServices process serial number before the foreground editor selects a startup command or path.
Finder document delivery still uses the AppKit callback.

The foreground editor reads the title bar preference before opening its first window. The default is a unified title bar.
Trame reserves space on the left for the native window controls. A separate title bar leaves the editor content below it.
The open and export controls stay in the wrapping toolbar. The capture chooser also wraps when the window is narrow.

Each real editor publishes its own File, Edit and View commands. The native menu follows the key window, the document state and the active shortcut bindings. AppKit supplies the standard window and editing items. Order commands stay on the canvas and keyboard because computing their availability scans the annotations. A native menu choice is checked again after the event pump, so it cannot start work after a close request or while a panel owns the window.

AppKit can ask for commands before the first frame or while another editor is current.
Query and close the palette and the shortcut sheet in the application's view registry with the target editor's instances.
Menu queries must leave the current editor unchanged.

Offscreen photo tests open real editor hosts. Register the default preferences and shortcuts before the first host
starts watching them. Use an in-memory theme catalogue and leave the user's profile untouched.

Open a PNG, JPEG, WebP or BMP from Finder, pass an explicit path, use the native Open panel, or drop an image on an editor. The package associates these formats as an alternate editor so it does not displace the user's default.

Finder and the picker deliver paths that only live for the callback. Keep owned paths in a bounded queue and open them after the frame. Finder has no drag data or pointer position. Keep its queue separate from drops and pass its paths to the worker without normalizing their Unicode spelling.

The empty editor takes the first file. If it already has a picture or a read in flight, open another editor so an incoming file cannot replace edits or a pending read. If the editor closes with a Finder request in its queue, open the file in a different window. Discard paths from the closing window's panel or drop queue. Accept copies only for drag and drop.

Enable the drop target when each editor opens, including offscreen editors. Offscreen tests use the same event path without registering an AppKit destination.
Hover checks for file data; the drop checks image extensions. Use the event's offer for both steps, including release on leave.
A leave or drop can arrive in the same poll as a later enter. Releasing the terminal offer keeps the later offer available.

Trame serves one window per CDP endpoint. The first editor owns the supplied port. The Finder check requests a second port through the first editor and verifies the second window's frame ID there. It reads the rendered pixels of a PNG and a BMP. The first connection stays open to check that the first document retains its edit.

Save As opens a native panel for PNG output. AppKit confirms replacement. The worker writes to the selected path without changing its spelling. Saving uses the same composition as the canvas, without the selection handles or crop guides. For an unedited image, the worker can read the original decoded pixels directly, including RGB under transparent pixels.

Each editor allows one asynchronous panel attached to its own window. Trame gives the callback ownership of the result. Open retains only the paths it can queue. Save retains only the destination. The editor processes both after the frame, outside the AppKit callback. Closing the editor discards a pending panel before hiding the window, so a late answer cannot start work or use a freed editor.

Trame currently unregisters the panel owner when AppKit requests close. The host can clear the close flag, but that does not register the owner again. Open and Save As need Trame to restore the owner when a close is cancelled.

After submission, the editor keeps its source pixels until the matching save attempt replies. This applies when the save tracker suppresses the result, too. An unrelated or duplicate result cannot end another save. A failed write keeps the document available for a retry.

The foreground editor loads the shared preferences and language before opening a window. Trame reads custom themes on a task.

Trame rasterizes the canvas on the CPU and presents through Metal. The editor reads, decodes and prepares each photo on the chores pool. It captures the renderer's blend space before submission. The canvas and the export bind the same prepared texels without copying pixels.

The editor keeps the prepared texels for the life of the photo. The renderer holds its own reference, so a kept texture can disappear and bind again without another preparation. A blend space change discards the old preparation and schedules another from the original RGBA bytes. An export that needs the photo waits for this preparation.

Closing or replacing a photo cancels its pending result without waiting for the worker. A worker that prepares a different blend space owns a reference to the original RGBA bytes until it finishes. Cancelled or undeliverable results release their own references. A failed preparation does not install a texture or discard an already open document.

Metal export records the composition in offscreen tiles. Trame rasterizes the tiles on a worker. The editor polls until readback finishes, even if another window covers the editor. It releases any unread tiles when the export ends. The save worker joins the tiles and encodes the PNG. If an effect cannot be rendered, the export fails and the document stays open with all its edits.

The renderer accepts the default annotation shadow in an export. It can refuse a group with more than one filter, a non-normal blend, a shadow sigma above 8 pixels, or a shadow offset above 64 pixels on either axis. These are limits on rendered pixels, independent of the canvas zoom.

The foreground editor offers drawing, text, emphasis and crop. Redaction, insertion and picture transforms use other editor paths. This port keeps those paths out of the foreground editor while their task lifetimes depend on waiting during close.

Screen Capture lists displays only when the user asks. List Displays and Capture are separate requests. The list owns the names and stable IDs after the session closes. The interface shows one list entry at a time so each frame has a fixed amount of work. Capture uses the selected ID, even if display order changed.

Each request opens and closes its own ScreenCaptureKit session on a worker. Open checks existing Screen Recording permission without prompting. Denied explains which permission is missing. Unsupported explains the macOS 14 requirement. Failed reports a retryable error. Gone clears the old selection and asks for a new list. File editing and export work without permission and on macOS 13. The foreground editor does not implement resident capture commands or recording.

The worker takes packed RGBA and uses the same Metal preparation as file loads. The empty editor accepts the result only if it still has no document or load in flight. Otherwise a separate editor opens. Capture does not replace a document, its annotations, or its pending save. File requests already waiting take priority over capture delivery.

Cancel and close invalidate the request before the editor can accept a result. The detached worker closes its session and releases its frame even if the answer is no longer wanted. A counted Trame link keeps delivery safe after the window closes. The window does not wait for ScreenCaptureKit. Tests inject display lists and frames and never open a real capture session.
