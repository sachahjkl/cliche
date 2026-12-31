# Capture on macOS

The capture desk can open, load history and edit files without Screen Recording access. Its startup job resolves the
default save folder. It leaves ScreenCaptureKit alone. Only a capture command starts a session on the worker.

Trame checks the existing permission when it opens a session. A new request gets a new session. Keeping a session
across requests can turn revoked permission into an empty window list. The next request must also work after a grant.
An unavailable window capture must never fall back to a crop of the desktop. That crop can include other windows.
If the system returns an empty list, check the permission again. Keep the reason for a refusal through region
selection, including when a recording requested the selection.

Keep the typed denial until the interface chooses the recovery action. A translated error cannot identify a permission.
Give the system notification a distinct action ID so a workflow answer cannot open settings.
History keeps the action available after a notification disappears, including when a partial recording survives.
An editor with its own capture controls keeps the action beside the error. Trame owns the settings URL and bundle drag.

A region, colour or ruler command freezes the displays for interactive selection. All Screens requests the same set
without opening the selection overlay. Last Region and scrolling capture request only displays that intersect the
rectangle. A missing part of the rectangle invalidates a repeat capture. Pass explicit display numbers to Trame.
Trame checks each display and rejects a partial composition. A screen or window command uses only its own source.

A recording uses a separate worker so the capture queue remains available. The worker owns its stream, encoder and
partial file through finalization. It releases the request before posting the last message. A new recording can then
start without waiting for a thread to exit. Shutdown drains the worker before it frees the application.

The desk stops accepting jobs before shutdown. The worker finishes accepted saves, history changes and workflow
writes in order. It drops queued reads, uploads, captures and launches. A pending history load must run before
changes to that history. The cleanup request travels through the same submission queue as those writes. Adding
it directly to the pool's ready list can put cleanup ahead of requests that the pool has yet to admit.
Reserve one submission slot for the cleanup request. Count accepted jobs until a worker starts them, including
those that the pool moved to its ready list. This bound also applies when a worker falls behind a burst of requests.

If permission changes during a recording, keep the valid frames and tell the user why the recording stopped.
A stream that starts but gives no first frame has a deadline. An initial refusal or accepted cancellation keeps no file.
Cancellation can win until finalization commits to publishing the file. The next request waits for the terminal result.

AppKit applies `ignoresMouseEvents` to a whole window. A full-screen interactive overlay swallows clicks intended for
the recorded application. Use a small window for the controls and a separate click-through outline. Both use the same
logical display coordinates as the frozen selection. A window that cannot host the controls must not start a recording
without confirmation.

If a selection crosses displays, show the intersection with the display that contains the largest part in points.
Put the limitation in the recording controls so notification preferences cannot hide it.
Stream the exact display ID: Trame's region stream selects a display again.
Crop on the recording worker at the stream's native pixel scale. Keep the approved origin, bounds and scale.
A missing display, changed geometry or loss of coverage ends the recording. Never switch displays during a recording.
The history entry uses the encoded dimensions, which can differ from both the selection points and the source pixels.

The window thread gives the worker both window numbers. The worker excludes both at stream creation.
If either number is unavailable, refuse to record. Keep the two windows through finalization.
Only the Record button or the explicit Start menu command confirms the selection on macOS.
Repeated IPC, shortcut, palette and status-item capture requests cannot confirm it.
The History menu records the requested action before it leaves the frame. A stale Start cannot become Stop.
The Settings capture buttons only choose a new region. Disable them when they cannot do that.
While an editor can cancel Quit, disable recording controls and reject their pending actions.
Cancelling Quit restores the controls for the current phase. Accepting Quit drops an unstarted selection and saves
an admitted recording, including valid frames from a recording that lost permission.

The resident owns recording notifications. A new editor can appear between the start and the last encoded frame.
Never deliver a recording result to that editor. Use the history window or the configured system notification.
