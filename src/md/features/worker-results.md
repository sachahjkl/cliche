# Worker results

Admission reserves storage through the last result of a job. If the interface falls behind, it gets a refusal at
submission. It never loses a result for a job it already accepted. A refused submission still consumes its job.
Keep independent limits for ordinary work and clipboard encoding so neither can use the other's slots.

There is one publisher per task pool and one consumer. The publishers reserve positions in one FIFO. A publisher
commits its position after filling it. If the consumer meets an uncommitted position, it returns at once. The publisher
wakes the interface after commit. Reserve the task pools' ready storage before starting them: a submission can move
from the submission ring to the ready list, where an allocation failure can also lose it. Open admission only after
both pools have a worker.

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
after the join. Active cancellation, such as discarding a scrolling capture or cancelling a save, still gives
the interface its normal terminal result.
