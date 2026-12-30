type: Fixed

**Keep macOS responsive while copying:** Prepare images and text off the interface thread. Publish copies in command order, even when a later copy is ready first.
Text fields in the editor, History, preferences and workflows share that order for Copy, Cut and Paste.
Pasting into the canvas or uploading from the clipboard waits for earlier copies and reads before later copies.
