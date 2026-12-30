# Clipboard publication on macOS

The anchor owns writes, so a copy already accepted by the editor can finish after the document closes.
An editor receipt names the editor by ID. It cannot deliver a notice to another editor.
Reserve a ticket when a copy command starts, before the editor renders or a worker starts. An upload issues its
copy command when the successful upload result reaches the interface. The work and copy pools prepare in parallel.
The oldest ticket can publish or read. The anchor waits for the write reply for each Cliche copy. A failed
preparation, refusal or cancellation retires its ticket. A late result cannot use a slot reserved for another ticket.

History rows and the explicit selection can change in place. Trame's fixed-row snapshot borrows immutable row
storage; it cannot snapshot these rows. Instead, capture a fixed number of rows per interface turn. Check the
selection, row order and history generation before each batch. If any change during capture, refuse the copy.
The worker receives only retained field values in display order. Once capture ends, later changes cannot affect
the copy. The interface does not join text, encode clipboard images, copy payload bytes or call the pasteboard.

A nonzero request ID transfers the preparation to Trame. It does not confirm publication.
Only a matching write reply from the anchor ends a receipt. A failed reply never reports success.
A workflow copy keeps its node running until that reply; a downstream node cannot race the copy.
On shutdown, stop admitting work and discard undelivered results on the worker. Retire outstanding receipts without
sending notices or resuming workflow nodes. Trame owns all submitted preparations until it releases them.

An upload notice can preview the address. History and the clipboard keep the full address.

The annotation field and the History window's fields reserve tickets in the same queue at the gesture.
Trame owns their capture, preparation, write replies, cut validation and paste delivery. Cliche only grants
the head and wakes the next owner through a retained wake target. A target identifies one window lifetime.
The window's host stays alive through cancellation, including cancellation during destruction.

Trame can release a field ticket after submission but before its window polls. Before granting the next ticket,
pump that window without consuming its input. This puts any accepted write on the native serial queue first.
If the window was destroyed, Trame discarded its unsent write. A submitted write can still publish after cancellation.

Cancel field commands on logical closure, minimization and before replacing an editor document. Tick the
Trame states before waiting, even if a window cannot build. Bound the wait by the earliest field deadline or
the head Cliche preparation deadline. Trame supplies a separate deadline for the anchor's submitted write.

Canvas Paste and clipboard upload reserve at the gesture, before requesting a clipboard format. Only the head
can start a read. Keep its ticket through format fallback and worker preparation so a later copy cannot overtake
the read. Match replies to the request and its window lifetime. Match prepared results to the ticket and its
recipient before delivery. The anchor polls for both commands, even when hidden, without consuming editor field input.
A copy export waits for an earlier canvas paste to reach the document. It cannot wait for a paste with a later ticket.

The interface takes ownership of reply storage without copying it. Worker code reads and frees that storage.
Keep an empty storage owner for each submitted native read, even after its ticket expires or is canceled.
This keeps disposal off the interface thread when a reply arrives late or when the worker refuses admission.
Cancel editor reads on closure, minimization or document replacement. A late reply or result cannot resume
a canceled command. Start workflow runs from a file list in bounded groups.

The resident installs the startup workflows before it dispatches a command. Give offscreen fixtures
their own loaded set before taking worker results. Otherwise the admission retry loads the profile
and can replace a pending clipboard workflow with a different graph that has the same ID.
