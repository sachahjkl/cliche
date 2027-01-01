# Worker results

Admission reserves storage through the last result of a job. If the interface falls behind, it gets a refusal at
submission. It never loses a result for a job it already accepted. A refused submission still consumes its job.
Keep independent limits for ordinary work and clipboard encoding so neither can use the other's slots.

There is one publisher per task pool and one consumer. The publishers reserve positions in one FIFO. A publisher
commits its position after filling it. If the consumer meets an uncommitted position, it returns at once. The publisher
wakes the interface after commit. Reserve the task pools' ready storage before starting them: a submission can move
from the submission ring to the ready list, where an allocation failure can also lose it. Open admission only after
both pools have a worker.

Prepare the preference writer on the startup worker before opening a window. Building its initial mirror can
block. Window creation and capture permission requests keep their existing thread and order.
Bind the writer's wake to the resident anchor before the first save. Wait on this anchor even while a host is visible.
If the journal needs a larger buffer, the writer wakes the normal event loop when that buffer is ready.
Retry through the usual preference save after the wake. A write failure reports once without scheduling another save.
Export the first crash report snapshot on a startup worker before installing the crash handler.
Only the resident that first claims the process source can publish. The source outlives the resident and the writer.
After a successful write, publish the exact text through Trame's snapshot callback.
A failed startup export or write keeps the last snapshot.

Start the shared window chores before starting capture workers or accepting instance commands. This prevents
an editor host from retrying chores creation on the interface thread. If the chores allocation fails, release the
instance before preparing editor DevTools or opening a window. If capture or instance startup fails later, stop
the capture workers before stopping the chores. DevTools remains optional after the chores start.

The initial capture worker result can arrive before any window exists. Take a first batch before waiting for a wake.
When a batch returns slots, retry outstanding workflow writes and desktop integration once.
An uploader mutation can fail after admission. In that case, keep the current list and default uploader and
transfer only the error to the settings page.

A countdown has one pending position per job. A later tick replaces the value at that position. The zero stays before
the capture result. A backend change stays after it. Neither needs separate payload allocation.
The consumer takes at most 16 messages per turn with fixed storage. An unread terminal result keeps its job slot.

At shutdown, stop admission before queuing cleanup on the capture pool. One extra task position stays available for
cleanup. The cleanup callback can own one final workflow snapshot. Write it after the earlier writes, without
a result slot: the event loop no longer takes results. Log a failed write if shutdown discards its unread result.
Retain skipped jobs until both pools join because the copy pool can still read their pixels. Free unread results
after the join. Complete unread image saves in their tracker and log their outcomes on the shutdown worker.
Keep the save controls and pixel owners until the workers stop. Do not start new interface work from these replies.

## Intermediate window closure

Remove a closing editor, pin or overlay from the active windows. Detach preference watches and file-picker storage
before beginning host retirement. Keep the host and its owner at stable addresses until Trame reports it ready.
The recording controls can reopen on a different output while the previous controls and outline still retire.
Trame keeps the renderer alive until the last host releases it.

Check retired hosts between frames. Allow about one frame between retries when there is no other wake.
A renderer waiting for a successor with a usable surface can wait for the next window event.
Submit detached storage on the chores as soon as its owner releases it, even while other hosts still retire.
If the chores refuse it, keep the list and schedule a retry even with no visible window.
Leave any remaining list to the final shutdown worker.
During shutdown, withdraw all hosts together before stopping their producers. Then begin retiring the remaining hosts
and wait on the shutdown worker.
Finish native destruction on the interface thread after that wait. Use the same shutdown deadline.
The offscreen tool also separates readiness from destruction. A refusal keeps the window owner, wake target and
preference watch. Release application data only once Trame can finish the close.

## Resident shutdown

Only a confirmed application quit or restart enters shutdown. Hiding History and closing an editor keep the resident
running. After the last decision and any placement capture, close instance admission and withdraw the shared hosts.
Trame closes their post queues before native withdrawal. This includes detached view windows.
Keep the notification anchor, window state and callback data alive until their producers stop.
On the interface thread, detach Setup and its preference watch, unregister native hotkeys and cancel AppKit panels.

Stop the updater on a shutdown worker. It stops sending news and waits for local placement without joining network
requests. Update preferences still publish from a frame without taking the updater mutex.
On Linux and Windows, initialize Setup before starting the updater. Give the updater the executable path saved at
startup: after replacement, the old executable can be unlinked. Trame records the new version under the placement
lock as part of the update. The capture worker has no role in this write.
An installed update also leaves a separate restart request. Check for idle after each turn, even without new status.
An open pin keeps the resident active, even when minimized. Its pixels and placement live only in this process.
Closing the last pin can allow the restart.
A regular quit takes priority. The restart control can still request a restart directly.
Work that is already running on the capture worker remains subject to the shutdown deadline.
Join the workers and discard closed posts before tearing down the windows.

Detach persistence from the windows before destroying them on the interface thread.
Flush it on a worker. Keep the instance name through the last write.
Release it before launching Setup's installed copy or restarting with the executable path saved at startup.
Use the final preference and workflow results even if the interface already reported a write error.
If either write fails, log it and finish the normal exit without launching a replacement.
If both succeed, keep the requested restart arguments.
If startup cannot resolve the preference path, no writer can save the registry. Refuse relaunch even if stopping
the closed writer succeeds. The resident cannot prove that the next process will recover its settings.

Arm one watchdog after confirmation and before the resident begins teardown.
On macOS, keep an unstarted recording selection until watchdog admission because cancelling it can hide a window.
Keep the same 60-second deadline through each worker phase, between phases and through the last native destructor.
The native pump is active only during each worker phase. Each phase inherits the process deadline.
If Trame refuses the initial watchdog, leave all resources with the caller. A retry uses the same absolute deadline.
If Trame refuses a worker after teardown starts, exit with an error without releasing the resources it was to retire.
If the deadline expires after admission, Trame exits the process with status 124.
