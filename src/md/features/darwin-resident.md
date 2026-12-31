# The macOS capture desk

The bundle runs one resident capture desk. Its history, workflows and settings use the same models and commands as
the other platforms. AppKit supplies window chrome, the menu bar, Finder delivery and file panels.

An ordinary launch opens History. Closing the window hides it without ending the instance. Dock reopen restores a
visible or minimized window first. If AppKit has no such window, it asks the desk to show History. Quit goes through
the resident loop. Each editor can cancel the request. An accepted quit waits for image saves to reply and gives
an active recording time to finish. The instance stops taking commands before final writes and keeps its name until
cleanup finishes.

Launch requests and Finder events use different transports. The instance server borrows a message only during delivery.
Validate it and copy its arguments before accepting it. Refuse malformed requests, failed copies and a full inbox.
Reserve a slot for Quit. Its admission pauses further requests until the editor cancels Quit or the server closes.
A ping checks admission without using a slot. The finish command requires an active manual capture with a frame.

Dispatch at most one command per turn. A one-shot capture can wait while another capture runs.
It keeps its original place in the capture order and counts against the same limit until dispatch.
Readiness only includes work that can run now. A waiting capture must not keep an idle window awake.
The listener owns no editor or document. A command acknowledgement says that the desk owns the request.
It cannot guarantee screen access, a successful capture or completion before Quit.

Trame routes Finder batches to the key document owner. The resident registers its anchor explicitly so cold launches
and launches without a key document have a recipient. Trame registers History and editor hosts from their callbacks.
Release a host's registration when it hides so it cannot retain an assigned batch without a frame to take it.

The anchor, History and resident editors put delivered batches in one FIFO. The desk opens one image per event turn
and preserves each path's spelling, including combining characters. An explicit `--open` does not open History first.
A request to quit pauses document opens. If an editor cancels Quit, restore anchor admission and wake the FIFO.
On actual shutdown, retire the host registrations and the anchor before pumping native completions.

The process resolves paths, preferences, workflows and saved view state on a startup worker before creating AppKit
windows. Secondary launches use the instance server without reading preferences from disk. History loads on the
resident worker. Startup does not create a capture session or request permission.
Only a capture command starts capture. Capture results return through the shared flow and workflow engine.

The desk's AppKit menu uses the active key map and the same actions as the palette. History, Preferences and Workflows
share a single Host. Trame delivers its menu commands between complete builds. Check the current page, selection and
view registry after the input prefix. Apply requests that depend on that state before later input can change it.
An accepted hide retires the remaining commands. Actual window teardown stays outside delivery.

The resident anchor has no Host. It dispatches only app-wide menu commands at their input positions in its own poll.
It still admits Finder batches, Dock reopen and Quit even when no document window is open.

File panels attach to their owner window. The resident applies their results outside AppKit callbacks. Hiding the
desk cancels an outstanding panel. Finder requests survive the same close.

Finder manages the bundle. The command palette offers release notes on macOS because the command opens a web page.
The same command checks for updates on Linux and Windows. Keep its identifier so key bindings still work.
Settings points to System Settings for login items.
Control-Shift defaults leave Apple's screen capture keys and VoiceOver modifiers available.

The status menu keeps scrolling guidance outside the captured page. Finish commits the stitched image.
Cancel drops it. Each action has its own command identifier so a late cancellation cannot start another capture.
The finish command only goes to a running instance. Quitting cancels an active scrolling capture before its
worker releases the stream. While a page is moving, a queued capture waits without waking the resident in a loop.

Only a confirmed quit closes the post queues and invalidates native panel owners. Include hidden editors and detached
views. Detach file panel callbacks before cancelling native panels. The print worker owns its detached job until the
native call returns. It has no reference to a closed editor.

Stop an accepted recording without changing it to a discard. Join its recorder before closing admission on the
capture worker. The interface still delivers the terminal result, including a partial recording's notice and History
entry. Then join the capture worker and the window chores before discarding replies. Keep each host state alive until
its last drop callback returns. Destroy native resources and remove preference watches on the interface thread.

The shutdown test reads History after the fixture worker and the resident have both stopped.
The fixture and the resident each own a copy of the path. Neither can borrow a worker's temporary storage.
The reader also returns owned bytes. The test checks the entry after the read worker exits, then frees those bytes.

AppKit handles native completions while each final worker runs. Each worker has time to finalize media or flush
local storage, with a deadline so a stalled native completion or disk cannot retain the profile indefinitely.
Keep the profile lock through the last write. If a worker cannot start, exit with an error and keep its dependencies
alive. If an admitted worker exceeds its deadline, Trame exits the process with status 124.

The bundle has no Setup session. On platforms with Setup, detach it from the interface after closing the post queues
and before destroying views. Finish its work on a worker using the same session. Release the profile before launching
an installed copy.
