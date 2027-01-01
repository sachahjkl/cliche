# History worker admission

The resident capture desk and its native menu use the same history commands. The worker is the only writer of the
database. It runs accepted history jobs in order. A refused job has no result and the caller no longer owns its payload.

The worker returns accepted adds, trims and removals in order. The interface applies these changes outside the frame.
This keeps a refused job or a failed worker allocation from evicting visible entries. A capture can reserve its ID
before the reply, so a notification can select that entry when it appears. File deletion reports the worker's outcome.

A failed load reply cannot replace the visible history with an empty snapshot. The next show or history add can
request another load. Thumbnail requests keep their slot until their result arrives, including across a hide and show.
A refusal or failed allocation never consumes an in-flight slot.

On confirmed quit, collect the recorder's terminal message before joining the capture worker.
Give the last recording's entry to the existing cleanup task, without a result slot.
The cleanup task adds it once, after accepted history jobs. If none loaded the file, load it before the add.
This keeps the earlier entries when the initial load was delayed or refused.
