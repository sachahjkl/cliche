# Printing an editor image on macOS

Print uses the shared editor action and composition. It commits active annotation text and refuses an unfinished pointer gesture. Selection handles and crop guides are outside the printed image. An unedited image lends its immutable source to the worker. An edited image transfers the output of the existing tile join.

The Print command captures the editor's native owner generation on the interface thread, before it queues an export. The worker passes that generation to Trame. Trame opens the sheet on the AppKit thread and submits the approved page on the worker. A missing or retired generation cancels the request. It cannot attach to a reopened editor or another window.

Closing does not wait for printing. A native close retires the owner before the host handles it. An editor close command retires the owner outside the frame if it still owns the request. The normal unsaved-changes question follows. If the editor stays open, the host has a fresh generation for the next print.

Replacing a picture invalidates a queued action and drops its unfinished export. Each editor admits one active print. Closing or destroying the editor detaches its print, so the worker can finish after the editor releases its document. The worker frees detached data. The interface frees data after taking a completion. A cancelled request is silent. Report other results only for the document that owns the request.

The document, the Metal photo and any preparation in flight each retain the original pixels separately from the print.
Collecting a print releases only its own reference. Collecting the preparation and closing the document release theirs.
