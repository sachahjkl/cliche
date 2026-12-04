# Pure-Formula annotation studio and stitcher

`src_fm/`, `build.fm`, and `tests_fm/` provide a pure-Formula implementation of Cliche's core screenshot annotation studio, scrolling-capture stitcher, and image export pipeline over `gt:*` (`gui_toolkit/src_fm`) and `formula:image`. It compiles directly to a static ELF64 binary on Linux (or PE32+ on Windows) with zero Odin, C, Rust, or Zig dependencies.

## Value-typed marks and undo

Every mark (`Mark` in `src_fm/marks.fm`) is a flat plain-old-data struct with fixed-capacity inline storage for freehand pen points and label text. No mark holds pointers or heap slices.

- Single-mark mutations (`Mark_Add`, `Mark_Delete`, `Mark_Modify`, `Crop_Change`) serialize exact before/after bytes directly into `gt:undo.Stack`.
- Multi-step operations wrap pushes in `undo.stack_begin_group` and `undo.stack_end_group` so one undo or redo reverses the entire group.
- Worker jobs copy the active mark slice by value before running off-thread, eliminating shared-state races between the UI thread and background workers.

Refused: heap-allocated mark arrays or per-edit whole-document snapshots. Fixed-capacity POD marks avoid allocator overhead and keep undo slab entries bounded to one mark per edit.

## Scanline-bounded RGBA8 flattening

`flatten_to_rgba8` renders the cropped base capture and every visible mark onto a caller-provided RGBA8 pixel buffer.

- Base rows copy per scanline via `memory.bytes_copy`.
- `Pixelate_Redact` averages each `block x block` tile inside the mark rectangle in one pass and fills the tile uniformly so redacted content cannot be recovered.
- `Arrow` and `Freehand_Pen` evaluate signed-distance capsule coverage only across the exact horizontal x-span that intersects each scanline. This touches `O(length * width)` pixels instead of the full axis-aligned bounding box of diagonal strokes.
- `Callout_Number` and `Text_Label` draw badges and text via `formula:canvas.FONT_5X7` with zero external font files required during off-thread flattening.

## Vertical scrolling-capture stitcher

`Stitcher` joins consecutive scrolling frames into one tall RGBA8 image inside caller-provided pixel and hash buffers.

- Each incoming scanline is hashed with 64-bit FNV-1a (`formula:hash.fnv1a_64_bytes`), excluding optional right-edge scroll bar columns (`ignore_right_px`).
- Candidate overlaps scan from the largest possible overlap down to 1 row.
- Endpoint and midpoint row hashes reject non-matching overlaps in O(1); matching candidates undergo exact byte-for-byte comparison (`memory.bytes_equal`) before appending only the new scrolled rows.

Refused: hash-only overlap acceptance without byte verification. Exact byte verification costs little on the single winning overlap and prevents silent seam corruption from hash collisions.

## Non-blocking UI thread and headless determinism

The UI thread (`src_fm/app.fm`) never runs image decoding, flattening, stitching, PNG/QOI encoding, or file writes synchronously.

- Five dedicated `gt:tasks` channels isolate flatten, export, image load, stitch, and config persistence jobs so concurrent actions do not cancel one another.
- Atomic file output uses `formula:image.png_encode` or `formula:image.qoi_encode` followed by `gt:fsx.write_file_atomic`.
- Shutdown calls `tasks.pool_cancel_and_wait` on every active channel before releasing memory.
- Headless execution (`--frames=N`, `--seed=N`, `--bench`, and `tests_fm/test_cliche.fm`) runs through `gt:host` headless windows and `tasks.pool_step_inline` or bounded worker polls with zero OS windows opened.
