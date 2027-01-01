type: Fixed

**Responsive shutdown**: Cliche keeps processing desktop completions while it closes, and uses one time limit for the final writes.
The same time limit also covers native window destruction.
It starts as soon as the last editor answers, even if an image still needs to finish saving.
