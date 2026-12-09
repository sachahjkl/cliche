type: Fixed

**Faster editor Copy**: copying an unedited screenshot skips GPU readback, and clipboard PNG encoding runs on its own worker thread so it no longer waits behind history writes.
