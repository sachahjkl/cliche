# The graphics device at rest

While Cliche waits in the notification area with no window shown, keeping an open graphics device keeps NVIDIA's Linux
driver thread waking about 220 times per second and holds GPU memory. The toolkit's `host.Shared` rests the shared
renderer after 30 seconds (`host.REST_AFTER_DEFAULT`) with no visible window: `platform.wait_event(app.anchor, 0)` runs
the deadline callback, which calls `host.rest(&app.shared)` and releases the device, swap chains and surfaces.

## Decisions

- **Keep the toolkit's 30 s rest delay.** `app.shared.rest_after` stays at its default (`0`, 30 s). Resting immediately
  on hide is refused: hiding the region overlay to open the editor, or taking two screenshots a few seconds apart, must
  not pay a device rebuild.
- **Wake the device during capture.** `app_capture_start` calls `render.wake(&app.shared.r)` when the shared renderer
  rests and the capture will show a window (any overlay source, or a workflow with an `Annotate` node). Device creation
  then overlaps with screen capture on the worker. If that capture fails while the renderer still rests,
  `render.release_preloaded_device()` drops the unused preloaded device so it does not stay open in the background.
- **Upload textures on draw, after `frame_begin`.** `host_frame` calls `render.frame_begin` (which ends a rest and
  creates the new device) before `ui.draw_tree`. Uploading inside the custom draw callback avoids creating an
  intermediate CPU staging copy inside the resting renderer and handles device recovery with the same code path.
- **Drop VRAM on hide.**
  - `editor_picture_drop` calls `render.kept_release(&ed.tex)` so the hidden kept editor holds no picture texture at rest.
  - `overlay_hide` calls `overlay_texture_drop` so the frozen desktop texture does not stay in VRAM after selection.
  - `history_after_frame` already calls `history_textures_drop` and `workflow_textures_drop` when the main window hides.
- **Remake dropped surfaces on Windows re-show.** `host.host_hide` drops the renderer surface whenever a window is
  visible, but the pinned toolkit's Windows `hide_window`/`show_window` do not increment `Window.shown_again`.
  `app_host_hide` and `app_host_show` track `Host_Surface_State` per window and bump `Window.shown_again` on Windows
  when re-showing a window whose surface was dropped, so `host_frame` calls `render.surface_remake` (recovering Vulkan
  swap chains and D3D12 CPU-stage windows).
- **Check GPU texture limits only when awake.** While resting on Vulkan, `render.max_texture_size` returns a fallback
  value (`8192`). `overlay_show` and `editor_open_shot` check `max_texture_size` only when `render.has_device` is true
  so wide multi-monitor captures wake the device and use its real limit.
- **Every texture owner handles `device_generation`.**
  - **Editor** (`src/editor.odin`, `src/editor_export.odin`): `Editor.tex`, `Edit_Image`, and `Edit_Blur` each hold a
    `render.Kept_Texture` beside their pixels (`editor_pixels`, cloned pasted pixels, moved downscaled blur pixels) and
    refresh in `editor_canvas_draw` before both screen painting and `edit_export_record`. `editor_picture_show` releases
    `ed.tex` so same-size pixel changes (such as a flip) upload the new pixels.
  - **Overlay** (`src/overlay.odin`): `capture.Frame` can carry row padding (`stride != width * 4`), which
    `render.Kept_Texture` does not take. `overlay_texture` tracks `tex_gen` and `tex_uploaded` against
    `dc.renderer.device_generation`, uploading once across all output windows per capture and re-uploading after a rest
    or recovery.
  - **Pin** (`src/pin.odin`): `Pin` already owns `shot.rgba`; `Pin.tex` is a `render.Kept_Texture` refreshed in
    `pin_build`'s custom draw and released in `pin_close`.
  - **History and workflow views** (`src/history_view.odin`, `src/workflow_view.odin`): `History_Window.textures_gen`
    watches `app.shared.r.device_generation` in `history_build`; on any change while visible, thumbnails, preview and
    workflow thumbnails are dropped so the next build asks the worker again.
