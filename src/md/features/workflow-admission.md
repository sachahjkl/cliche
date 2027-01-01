# Workflow and settings admission

Worker admission consumes each job, even when it returns false. A refused workflow step finishes through its
normal Failed action. The pump advances the run after it has dispatched the current batch. A thumbnail is
optional; refusal of a thumbnail does not change the run.

A workflow write keeps the in-memory edit dirty until the worker admits a snapshot. A refusal stays visible and
the app retries after it takes worker results. A disk error stays visible and needs a new save request. Run
previews and serialize the graph after the frame. At quit, close admission before taking the last snapshot.
Use the reserved shutdown slot for a pending edit or save request, even if ordinary jobs occupy every slot.
An error from an earlier attempt alone does not request another write at a plain quit.

A relaunch needs the latest edit on disk. Seal admission and drain the capture worker before deciding what
still needs a write. The last workflow write supersedes earlier results, even if the interface did not read it.
If the edit is still dirty or the last write failed, save the current graph once on the shutdown worker.
If that save fails, finish quitting without launching the replacement.
Check both saved files and instance release at the launch call. The replacement can read the files immediately.

The serializer can return partial text after an allocation error. Discard that text before it reaches the
writer. If serialization or atomic replacement fails at quit, report the failure and keep the previous file.
If the workflow file cannot be read, use defaults for captures and leave the file in place. Disable changes
until a later start can read the file.

An uploader save or delete keeps its draft or confirmation until its own terminal result. A list refresh or
import cannot complete that operation. If the worker refuses the operation or the write fails, leave the input
available for retry or cancellation. The worker's result controls when the saved uploader becomes the default.

The save attempt belongs to the interface until a result or shutdown. Refusal ends that attempt immediately.
An auto-capture preference change starts its replacement thread before it stops the current run.
