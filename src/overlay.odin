package cliche

// The overlay of a region: one window over each output, each showing its part of the desktop as it was at the trigger
// (the frozen picture the worker read), dimmed outside what is chosen. The windows are views: the selection, the
// pointer and the decision are the overlay's, once, in desktop coordinates, so a rectangle can cross outputs
// (src/md/features/region-overlay.md). No transparency, nothing over the other programs' windows but a picture of them.
//
// Where the system cannot place a window on an output (no layer shell: GNOME on Wayland), the overlay is one fullscreen
// window the compositor places, and says which output that is (platform.window_output_name, from wl_surface.enter);
// until it has, and where it cannot, output_for_window guesses from the window's size (and the pointer, where the
// system says it). A selection then stays on that output.
//
// What the user does:
//   drag                 a rectangle, across outputs; it stays, the mouse and the keys adjust it
//                        (region.confirm_on_release: taken at the release)
//   drag a grip          a corner or an edge of the rectangle chosen resizes it, its inside moves it (the pointer's
//                        shape says which); a press elsewhere draws a new one
//   click                the window framed under the pointer (region.frame_windows, when the system says where windows
//                        are)
//   double click inside  the rectangle chosen
//   Enter, Space         the rectangle chosen, else the output under the pointer
//   arrows / Shift       move the rectangle a pixel (ten with Ctrl) / grow or shrink it from its bottom-right corner
//   Escape, right click  the rectangle dropped, or, with none, the region given up
// The colour picker (Overlay_Mode.Picker) is the same windows, undimmed, with no rectangle: a click takes the colour
// under the pointer (Shift: as rgb()), Enter the one under the pointer, the arrows move that point a pixel (ten with
// Ctrl), Escape gives it up.
// The ruler (Overlay_Mode.Ruler, ruler.odin) is the same windows, undimmed, with no rectangle: a drag draws a line, its
// length and angle beside it (Shift: a multiple of 45°); Escape or a right click ends it. It takes nothing.
// The decision is acted on after the frames (overlay_after_frame): no window is hidden from inside its own frame.

import "core:fmt"
import "core:log"
import "core:math"
import "gt:draw"
import "gt:font"
import host "gt:host"
import "gt:platform"
import "gt:render"
import "gt:ui"

MAGNIFIER_SIDE_PX :: 15    // logical pixels of the picture the magnifier shows, on each side
MAGNIFIER_ZOOM    :: 8     // how much it enlarges them
MAGNIFIER_GAP_PX  :: 24    // between the pointer and the magnifier
NUDGE_FAST        :: 10    // pixels a step with Ctrl
OUTLINE_PX        :: 1     // the outline of what is chosen, in the window's pixels (scaled)
HANDLE_PX         :: 7     // the side of a grip's square on the rectangle chosen, in the window's pixels (scaled)

Overlay_Decision :: enum u8 { None, Confirm, Cancel, Pick }

// What the overlay is for: a region (or a recording's), the colour picker, the ruler. Its source's (overlay_mode_of).
Overlay_Mode :: enum u8 { Region, Picker, Ruler }

overlay_mode_of :: proc(s: Source) -> Overlay_Mode {
	#partial switch s {
	case .Color: return .Picker
	case .Ruler: return .Ruler
	}
	return .Region
}

// One window of the overlay, over one output. On the heap: a Host stays where it is while it is open.
Overlay_Window :: struct {
	host:          host.Host,
	out:           Rect,   // the output it covers, logical
	visible:       bool,
	surface_state: Host_Surface_State,
}

Overlay :: struct {
	windows:  [dynamic]^Overlay_Window,
	// each window over the output it was made for (platform.open_overlay: no window animation, the keyboard at once);
	// false: one fullscreen window the compositor places (a desktop with no layer shell), whose output is guessed
	placed:   bool,
	visible:  bool,
	tex:          render.Texture,   // the frozen desktop (RGBA), uploaded on draw; dropped on hide
	tex_size:     [2]int,
	tex_gen:      u64,              // r.device_generation when tex was uploaded
	tex_uploaded: bool,
	sel:      Selection,
	pointer:  Point,            // logical, on the desktop
	has_pointer: bool,
	hover:    Rect,             // the window framed under the pointer
	has_hover: bool,
	decision: Overlay_Decision,
	chosen:   Rect,             // what Confirm takes
	mode:     Overlay_Mode,
	ruler:    Ruler,            // the ruler's line (mode .Ruler)
	picked:   [4]u8,            // what Pick takes
	pick_rgb: bool,             // its words as rgb() (Shift)
	hover_grip: Grip,           // the grip of the rectangle under the pointer (its shape)
	clicks:   Click_Track,      // the presses, for a double click
}

// Opens (where needed) and shows the overlay over the desktop the worker read: a region's, the colour picker or the
// ruler (`mode`). False: no window could open.
overlay_show :: proc(app: ^App, mode: Overlay_Mode) -> bool {
	o := &app.overlay
	if !app.has_desktop { return false }
	f := app.desktop.frame
	// Validate the frame before opening overlay windows so Windows never leaks an unrendered topmost window.
	if f.width <= 0 || f.height <= 0 || len(f.pixels) == 0 { return false }
	if !overlay_windows_match(app) { return false }
	r := &app.shared.r
	most := render.max_texture_size(r)
	// While resting on Vulkan, max_texture_size returns a fallback limit; check against the real limit only when awake.
	if render.has_device(r) && (int(f.width) > most || int(f.height) > most) {
		overlay_hide_windows(app)
		return false
	}
	o.tex_uploaded = false
	o.decision = .None
	o.has_hover = false
	o.has_pointer = false
	o.mode = mode
	o.ruler = {}
	o.hover_grip = .None
	o.clicks = {}
	if !o.placed { o.windows[0].out = overlay_output(app, o.windows[0]) }
	at := overlay_pointer_output(app)
	selection_reset(&o.sel, overlay_bounds_at(app, {at.x, at.y}))
	token := app_take_token(app)
	defer delete(token)
	// (the pointer's window last: where the system gives the keyboard to the last shown, it is there)
	for last in ([2]bool{false, true}) {
		for w in o.windows {
			if (w.out == at) != last { continue }
			if !o.placed { platform.set_fullscreen(w.host.win, true) }
			if !w.visible {
				app_host_show(&w.host, &w.surface_state)
				w.visible = true
			}
			w.host.settle = max(w.host.settle, 3)
		}
	}
	if !o.placed { platform.raise_window_token(o.windows[0].host.win, token) }   // (a placed window has the keyboard from its showing)
	o.visible = true
	return true
}

// The windows matched to the outputs the worker read: a window whose output is still there stays; an output with none
// gets a spare window moved there where the system lets it, else a new one; the windows left over close, after the new
// ones opened (one of them may hold the renderer). False: no window at all.
@(private = "file")
overlay_windows_match :: proc(app: ^App) -> bool {
	o := &app.overlay
	outs := app.desktop.outputs
	if len(outs) == 0 { return false }
	if len(o.windows) > 0 && !o.placed { return true }   // (one fullscreen window: on the compositor's output)
	wanted := make([dynamic]Rect, 0, len(outs), context.temp_allocator)
	for out in outs {
		has := false
		for w in o.windows { if w.out == out.rect { has = true } }
		for x in wanted { if x == out.rect { has = true } }   // (two outputs that mirror each other: one window)
		if !has { append(&wanted, out.rect) }
	}
	spare := make([dynamic]^Overlay_Window, 0, len(o.windows), context.temp_allocator)
	for w in o.windows {
		on := false
		for out in outs { if out.rect == w.out { on = true } }
		if !on { append(&spare, w) }
	}
	for out in wanted {
		if len(spare) > 0 && platform.overlay_move(spare[len(spare) - 1].host.win, overlay_area(out)) {
			pop(&spare).out = out
			continue
		}
		w := new(Overlay_Window)
		if !overlay_open(app, w, out) {
			free(w)
			continue
		}
		append(&o.windows, w)
		if !o.placed { break }   // (one fullscreen window covers what the compositor chooses)
	}
	for w in spare { overlay_window_close(app, w) }
	return len(o.windows) > 0
}

@(private = "file")
overlay_area :: proc(r: Rect) -> [4]int { return {int(r.x), int(r.y), int(r.w), int(r.h)} }

// Opens `w`'s window over `out`: placed on it (an overlay window); else, as the overlay's only window, a fullscreen
// window the compositor places. False: no window could open.
@(private = "file")
overlay_open :: proc(app: ^App, w: ^Overlay_Window, out: Rect) -> bool {
	o := &app.overlay
	area := overlay_area(out)
	title := APP_TITLE + " region"
	opts := host.Open_Options{title = title, size = {max(area[2], 1), max(area[3], 1)}, overlay = true, overlay_area = area, overlay_keyboard = .Exclusive}
	placed := host.host_open(&w.host, &app.shared, opts, overlay_build, app)
	if !placed {
		// (a fullscreen window cannot join placed ones: the compositor could put it on any output)
		if len(o.windows) > 0 || !host.host_open(&w.host, &app.shared, {title = title, size = {1280, 720}}, overlay_build, app) {
			log.error("the region's window cannot open")
			return false
		}
	}
	o.placed = placed
	w.out = out
	app_standard_follow(app, &w.host)
	views_window(app, &w.host)
	w.host.input = overlay_input
	w.host.close_asked = proc(h: ^host.Host) { (^App)(h.user).overlay.decision = .Cancel }
	w.host.after_input = 2
	app_wake_add(app, w.host.win)
	return true
}

// The one way a window of the overlay goes: closed, out of the list, freed.
@(private = "file")
overlay_window_close :: proc(app: ^App, w: ^Overlay_Window) {
	o := &app.overlay
	app_wake_remove(app, w.host.win)
	app_host_close(app, &w.host)
	for x, i in o.windows {
		if x == w { ordered_remove(&o.windows, i); break }
	}
	free(w)
}

// Hides every overlay window currently mapped by the OS, including newly opened Windows overlays if show aborts.
@(private = "file")
overlay_hide_windows :: proc(app: ^App) {
	o := &app.overlay
	for w in o.windows {
		if w.visible || (w.host.win != nil && platform.is_window_visible(w.host.win)) {
			app_host_hide(&w.host, &w.surface_state)
		}
		w.visible = false
	}
}

overlay_hide :: proc(app: ^App) {
	o := &app.overlay
	if !o.visible { return }
	overlay_hide_windows(app)
	overlay_texture_drop(app)
	o.visible = false
	o.decision = .None
}

// Releases the frozen desktop texture so it does not stay in VRAM while hidden.
overlay_texture_drop :: proc(app: ^App) {
	o := &app.overlay
	if o.tex != 0 { render.destroy_texture(&app.shared.r, o.tex) }
	o.tex, o.tex_size, o.tex_uploaded = 0, {}, false
}

// Ensures the frozen desktop picture is uploaded on `r` for the current device generation (handling row stride).
overlay_texture :: proc(app: ^App, r: ^render.Renderer) -> render.Texture {
	o := &app.overlay
	if !app.has_desktop || r == nil { return 0 }
	f := app.desktop.frame
	w, h := int(f.width), int(f.height)
	if w <= 0 || h <= 0 || len(f.pixels) == 0 { return 0 }
	if o.tex != 0 && o.tex_size != {w, h} {
		render.destroy_texture(r, o.tex)
		o.tex, o.tex_size, o.tex_uploaded = 0, {}, false
	}
	if o.tex == 0 {
		o.tex = render.create_texture_rgba(r, w, h, mips = false)
		if o.tex == 0 { return 0 }
		o.tex_size = {w, h}
		o.tex_uploaded = false
	}
	if !o.tex_uploaded || o.tex_gen != r.device_generation {
		render.update_texture_rgba(r, o.tex, 0, 0, w, h, f.pixels, int(f.stride))
		o.tex_gen = r.device_generation
		o.tex_uploaded = true
	}
	return o.tex
}

// The texture goes with the renderer: before the windows close.
overlay_destroy :: proc(app: ^App) {
	overlay_texture_drop(app)
}

// After the shutdown closed the windows' hosts (app_windows_close: the renderer's own last): the windows freed.
overlay_free :: proc(app: ^App) {
	o := &app.overlay
	for w in o.windows { free(w) }
	delete(o.windows)
	o.windows = nil
}

// Before the frames: the output the fullscreen window covers now (its size is known once it is fullscreen).
overlay_prepare :: proc(app: ^App) {
	o := &app.overlay
	if o.placed || len(o.windows) == 0 { return }   // (a placed window is on the output it was made for)
	w := o.windows[0]
	out := overlay_output(app, w)
	if out != w.out {
		w.out = out
		if !o.sel.has_rect { selection_reset(&o.sel, out) } else { o.sel.bounds = out; selection_set(&o.sel, o.sel.rect) }
	}
}

// After the frames: what the user decided, acted on.
overlay_after_frame :: proc(app: ^App) {
	o := &app.overlay
	switch o.decision {
	case .None:
	case .Confirm:
		o.decision = .None
		app_region_confirmed(app, o.chosen)
	case .Cancel:
		o.decision = .None
		app_region_cancelled(app)
	case .Pick:
		o.decision = .None
		app_color_picked(app, o.picked, o.pick_rgb)
	}
}

// Where a selection stays (region-overlay.md): the fullscreen window's output; a recording's or a scrolling capture's,
// the output that holds `p` (the scrolling capture's wheel and pointer are for one window); else the box around every
// output.
@(private = "file")
overlay_bounds_at :: proc(app: ^App, p: Point) -> Rect {
	o := &app.overlay
	if !o.placed && len(o.windows) > 0 { return o.windows[0].out }
	if app.capture_use != .Picture { return overlay_output_at(app, p) }
	return outputs_bounds(app.desktop.outputs)
}

// The output that holds `p` (logical, on the desktop); else the pointer's at the trigger.
overlay_output_at :: proc(app: ^App, p: Point) -> Rect {
	if i := output_at(app.desktop.outputs, p); i >= 0 { return app.desktop.outputs[i].rect }
	return overlay_pointer_output(app)
}

// The output the pointer is on, as the capture session said; else the first.
@(private = "file")
overlay_pointer_output :: proc(app: ^App) -> Rect {
	outs := app.desktop.outputs
	if len(outs) == 0 { return {} }
	if app.desktop.has_pointer_output {
		for o in outs { if o.id == app.desktop.pointer_output { return o.rect } }
	}
	return outs[0].rect
}

// The output a fullscreen window covers: from its size (logical) and the pointer, as output_for_window decides.
@(private = "file")
overlay_output :: proc(app: ^App, w: ^Overlay_Window) -> Rect {
	outs := app.desktop.outputs
	if len(outs) == 0 { return {app.desktop.frame.origin.x, app.desktop.frame.origin.y, 0, 0} }
	// (the compositor's word first: two monitors of the same size cannot be told apart by the window's)
	if name := platform.window_output_name(w.host.win); name != "" {
		for out in outs { if out.name == name { return out.rect } }
	}
	scale := overlay_scale(w)
	size := [2]i32{i32(math.round(f32(w.host.win.size.x) / scale)), i32(math.round(f32(w.host.win.size.y) / scale))}
	hint: Maybe(Point)
	if p, ok := pointer_on_desktop(); ok { hint = p }
	i := output_for_window(outs, size, nil, hint)
	return outs[max(i, 0)].rect
}

@(private = "file")
overlay_scale :: proc(w: ^Overlay_Window) -> f32 {
	s := w.host.win != nil ? w.host.win.dpi_scale : 1
	return s > 0 ? s : 1
}

// A point of the window (its pixels) on the desktop (logical). A point outside the window (a drag gone to another
// output: the system keeps sending it here) lands on that output.
@(private = "file")
overlay_point :: proc(w: ^Overlay_Window, p: [2]f32) -> Point {
	s := overlay_scale(w)
	return {w.out.x + i32(math.floor(p.x / s)), w.out.y + i32(math.floor(p.y / s))}
}

@(private = "file")
overlay_input :: proc(h: ^host.Host, events: []platform.Event) -> []platform.Event {
	app := (^App)(h.user)
	o := &app.overlay
	w := container_of(h, Overlay_Window, "host")
	frames := app.desktop.have_rects && app.settings.frame_windows
	for e in events {
		#partial switch e.kind {
		case .Mouse_Move:
			o.pointer, o.has_pointer = overlay_point(w, e.pos), true
			switch o.mode {
			case .Region: selection_move(&o.sel, o.pointer)
			case .Ruler:  ruler_move(&o.ruler, o.pointer, .Shift in e.mods)
			case .Picker:
			}
		case .Mouse_Press:
			p := overlay_point(w, e.pos)
			o.pointer, o.has_pointer = p, true
			if e.button == .Right { overlay_escape(o); continue }
			if e.button != .Left { continue }
			switch o.mode {
			case .Picker: overlay_pick(app, p, .Shift in e.mods); continue
			case .Ruler:  ruler_press(&o.ruler, p); continue
			case .Region:
			}
			// (a double click inside what is chosen takes it; its first click took the inside, and moved nothing)
			if click_double(&o.clicks, p, ui.now_ms()) && o.sel.has_rect && rect_contains(o.sel.rect, p) {
				selection_release(&o.sel, p)
				overlay_confirm(o, o.sel.rect)
				continue
			}
			if selection_take(&o.sel, p) != .None { continue }   // (a grip of what is chosen: moved or resized)
			o.sel.bounds = overlay_bounds_at(app, p)   // (a recording's: the output of the press)
			selection_press(&o.sel, p)
		case .Mouse_Release:
			if e.button != .Left || o.mode == .Picker { continue }
			p := overlay_point(w, e.pos)
			if o.mode == .Ruler {
				ruler_release(&o.ruler, p, .Shift in e.mods)
				continue
			}
			switch selection_release(&o.sel, p) {
			case .Click:
				if r, ok := frame_pick(app.desktop.windows, p, o.sel.bounds, frames); ok { overlay_confirm(o, r) }
			case .Rect:
				if app.settings.confirm_on_release { overlay_confirm(o, o.sel.rect) }
			case .Adjusted, .Held, .None:   // (adjusted: it stays chosen, Enter or a double click takes it)
			}
		case .Key_Press:
			switch o.mode {
			case .Region: overlay_key(app, e)
			case .Picker: overlay_picker_key(app, e)
			case .Ruler:  if e.key == .Escape { o.decision = .Cancel }
			}
		}
	}
	// (the window framed under the pointer, while no rectangle is chosen or dragged; else the grip under it)
	o.has_hover = false
	o.hover_grip = .None
	if o.has_pointer && o.mode == .Region && !o.sel.dragging {
		if o.sel.has_rect {
			o.hover_grip = selection_grip_at(&o.sel, o.pointer)
		} else {
			o.hover, o.has_hover = frame_pick(app.desktop.windows, o.pointer, overlay_bounds_at(app, o.pointer), frames)
		}
	}
	// (what this window changed shows on the others too: the selection, the magnifier gone to another output)
	if len(events) > 0 {
		for x in o.windows { if x != w && x.visible { x.host.settle = max(x.host.settle, 2) } }
	}
	return nil   // (the overlay's interface is its picture: nothing goes to widgets)
}

@(private = "file")
overlay_key :: proc(app: ^App, e: platform.Event) {
	o := &app.overlay
	step: i32 = .Ctrl in e.mods ? NUDGE_FAST : 1
	d: Point
	#partial switch e.key {
	case .Escape: overlay_escape(o); return
	case .Return, .Space:
		if o.sel.has_rect {
			overlay_confirm(o, o.sel.rect)
		} else {
			at := o.has_pointer ? overlay_output_at(app, o.pointer) : overlay_pointer_output(app)
			overlay_confirm(o, rect_clamp(at, o.sel.bounds))
		}
		return
	case .Left:  d = {-step, 0}
	case .Right: d = {step, 0}
	case .Up:    d = {0, -step}
	case .Down:  d = {0, step}
	case: return
	}
	if .Shift in e.mods { selection_resize(&o.sel, d) } else { selection_nudge(&o.sel, d) }
}

// The colour picker's keys: Enter takes the colour under the point (Shift: as rgb()), the arrows move the point (the
// system's pointer stays: only the pixel read moves), Escape gives it up.
@(private = "file")
overlay_picker_key :: proc(app: ^App, e: platform.Event) {
	o := &app.overlay
	step: i32 = .Ctrl in e.mods ? NUDGE_FAST : 1
	d: Point
	#partial switch e.key {
	case .Escape: o.decision = .Cancel; return
	case .Return, .Space:
		if o.has_pointer { overlay_pick(app, o.pointer, .Shift in e.mods) }
		return
	case .Left:  d = {-step, 0}
	case .Right: d = {step, 0}
	case .Up:    d = {0, -step}
	case .Down:  d = {0, step}
	case: return
	}
	if !o.has_pointer { return }
	b := o.sel.bounds
	o.pointer = point_clamp(o.pointer + d, {b.x, b.y, b.w - 1, b.h - 1})
}

// The colour of the pixel at `p` taken (Pick), from the frozen picture: no capture, one pixel read.
@(private = "file")
overlay_pick :: proc(app: ^App, p: Point, rgb: bool) {
	o := &app.overlay
	c, ok := frame_pixel(app.desktop.frame, p)
	if !ok { return }
	o.picked, o.pick_rgb = c, rgb
	o.decision = .Pick
}

// The pointer's shape over the overlay: the grip it is on or holds, else a cross.
@(private = "file")
overlay_cursor :: proc(o: ^Overlay) -> platform.Cursor {
	if o.mode != .Region { return .Crosshair }
	g := o.hover_grip
	if o.sel.dragging { g = o.sel.grip }   // (a new rectangle being drawn: None, a cross)
	switch g {
	case .None:     return .Crosshair
	case .Move:     return .Move
	case .N, .S:    return .Resize_V
	case .E, .W:    return .Resize_H
	case .NW, .SE:  return .Resize_NWSE
	case .NE, .SW:  return .Resize_NESW
	}
	return .Crosshair
}

@(private = "file")
overlay_escape :: proc(o: ^Overlay) {
	if o.sel.has_rect || o.sel.dragging {
		selection_reset(&o.sel, o.sel.bounds)
		return
	}
	o.decision = .Cancel
}

@(private = "file")
overlay_confirm :: proc(o: ^Overlay, r: Rect) {
	if rect_empty(r) { return }
	o.chosen = r
	o.decision = .Confirm
}

// What one frame of one window draws, from the overlay's state (frame memory).
@(private = "file")
Overlay_Draw :: struct {
	app:        ^App,
	tex:        render.Texture,
	frame:      Frame_Place,
	out:        Rect,      // the output this window covers
	win_scale:  f32,
	dim:        f32,       // how dark the picture is outside what is chosen (region.dim)
	lit:        Rect,      // what is chosen or framed (empty: none)
	has_lit:    bool,
	pointer:    Point,
	magnifier:  bool,
	label:      string,
	font:       font.Font_Id,
	font_size:  f32,
	handles:    bool,      // the grips' squares on what is chosen
	swatch:     [4]u8,     // the colour under the pointer (the picker), beside the label
	has_swatch: bool,
	line:       bool,      // the ruler's line, from `line_from` to `line_to` (logical), its words `measure` beside it
	line_from:  Point,
	line_to:    Point,
	measure:    string,
	measure_w:  f32,       // their width at font_size
}

// Where the frozen picture is on the desktop.
@(private = "file")
Frame_Place :: struct { origin: [2]i32, scale: f32 }

overlay_build :: proc(h: ^host.Host, size: ui.Vec2) {
	app := (^App)(h.user)
	o := &app.overlay
	w := container_of(h, Overlay_Window, "host")
	// (the magnifier on the window the pointer is over only: the others show what is chosen)
	here := o.has_pointer && rect_contains(w.out, o.pointer)
	d := ui.frame_new(Overlay_Draw)
	d^ = {app = app, frame = {app.desktop.frame.origin, app.desktop.frame.scale}, out = w.out, win_scale = overlay_scale(w), dim = app.settings.dim,
		pointer = o.pointer, magnifier = app.settings.magnifier && here, font = app.shared.font, font_size = ui.font_size()}
	// (no widget takes the pointer here: the shape is asked of the state, which the host gives the window after the build)
	h.state.cursor_request = overlay_cursor(o)
	switch o.mode {
	case .Picker:
		// (the colours as they are: no shade; the magnifier always, it is the picker's tool)
		d.dim, d.magnifier = 0, here
		if o.has_pointer {
			if c, ok := frame_pixel(app.desktop.frame, o.pointer); ok {
				d.swatch, d.has_swatch = c, true
				d.label = fmt.tprintf("%s   %d, %d", color_pick_text(c, false), o.pointer.x, o.pointer.y)
			}
		}
	case .Ruler:
		// (no shade: what is measured is seen as it is; the magnifier as region.magnifier says, for the line's ends)
		d.dim = 0
		if o.has_pointer { d.label = fmt.tprintf("%d, %d", o.pointer.x, o.pointer.y) }
		if o.ruler.has_line {
			d.line, d.line_from, d.line_to = true, o.ruler.from, o.ruler.to
			d.measure = ruler_label(o.ruler.from, o.ruler.to)
			d.measure_w = ui.text_width(d.font, d.font_size, d.measure)
		}
	case .Region:
		switch {
		case o.sel.has_rect:  d.lit, d.has_lit = o.sel.rect, true
		case o.has_hover:     d.lit, d.has_lit = o.hover, true
		}
		// (no squares while a new rectangle is drawn: its corner follows the pointer)
		d.handles = o.sel.has_rect && !(o.sel.dragging && o.sel.grip == .None)
		if d.has_lit { d.label = fmt.tprintf("%d x %d", d.lit.w, d.lit.h) } else if o.has_pointer { d.label = fmt.tprintf("%d, %d", o.pointer.x, o.pointer.y) }
	}
	ui.next({fixed_x = 0, fixed_y = 0, width = ui.px(size.x), height = ui.px(size.y)})
	b := ui.build_box({}, "###overlay")
	b.custom, b.custom_user = overlay_draw, d
}

// Logical (desktop) to the window's pixels.
@(private = "file")
to_window :: proc(d: ^Overlay_Draw, r: Rect) -> draw.Rect {
	s := d.win_scale
	x0 := f32(r.x - d.out.x) * s
	y0 := f32(r.y - d.out.y) * s
	return {{x0, y0}, {x0 + f32(r.w) * s, y0 + f32(r.h) * s}}
}

// Logical (desktop) to the picture's pixels.
@(private = "file")
to_picture :: proc(d: ^Overlay_Draw, r: Rect) -> draw.Rect {
	s := d.frame.scale
	x0 := f32(r.x - d.frame.origin.x) * s
	y0 := f32(r.y - d.frame.origin.y) * s
	return {{x0, y0}, {x0 + f32(r.w) * s, y0 + f32(r.h) * s}}
}

@(private = "file")
overlay_draw :: proc(b: ^ui.Box, user: rawptr, dc: ^draw.Context) {
	d := (^Overlay_Draw)(user)
	d.tex = overlay_texture(d.app, dc.renderer)
	win := to_window(d, d.out)
	if d.tex != 0 { draw.image(dc, d.tex, win, to_picture(d, d.out)) }
	dim := draw.Color{0, 0, 0, d.dim}
	if !d.has_lit {
		draw.rect(dc, win, dim)
	} else {
		// (what is chosen, cut to this window: a rectangle across outputs has its part here, or none)
		l := to_window(d, d.lit)
		l.min, l.max = clamp_into(l.min, win), clamp_into(l.max, win)
		// (four bands around what is chosen: it stays as bright as the screen was)
		draw.rect(dc, {win.min, {win.max.x, l.min.y}}, dim)
		draw.rect(dc, {{win.min.x, l.max.y}, win.max}, dim)
		draw.rect(dc, {{win.min.x, l.min.y}, {l.min.x, l.max.y}}, dim)
		draw.rect(dc, {{l.max.x, l.min.y}, {win.max.x, l.max.y}}, dim)
		full := to_window(d, d.lit)
		px := max(math.round(OUTLINE_PX * d.win_scale), 1)
		draw.rect(dc, full, {1, 1, 1, 0.9}, 0, px)
		if d.handles { overlay_handles(d, dc, full) }
	}
	if d.line { overlay_ruler(d, dc, win) }
	if d.magnifier && d.tex != 0 { overlay_magnifier(d, dc, win) }
}

// The ruler's line, through the middle of its end pixels, a dark edge under a light line (it reads on any picture),
// a tick across each end, and its words in a box beside its middle, kept inside the window.
@(private = "file")
overlay_ruler :: proc(d: ^Overlay_Draw, dc: ^draw.Context, win: draw.Rect) {
	s := d.win_scale
	half := [2]f32{0.5, 0.5} * s
	a := to_window(d, {d.line_from.x, d.line_from.y, 1, 1}).min + half
	b := to_window(d, {d.line_to.x, d.line_to.y, 1, 1}).min + half
	px := max(math.round(OUTLINE_PX * s), 1)
	draw.line(dc, a, b, px * 3, {0, 0, 0, 0.6})
	draw.line(dc, a, b, px, {1, 1, 1, 1})
	dir := b - a
	length := math.sqrt(dir.x * dir.x + dir.y * dir.y)
	normal := length > 0 ? [2]f32{-dir.y, dir.x} / length : [2]f32{0, 1}
	tick := normal * HANDLE_PX * s
	for end in ([2][2]f32{a, b}) {
		draw.line(dc, end - tick, end + tick, px * 3, {0, 0, 0, 0.6})
		draw.line(dc, end - tick, end + tick, px, {1, 1, 1, 1})
	}
	fs := d.font_size
	box := [2]f32{d.measure_w + fs, fs * 1.6}
	// (beside the middle, on the side of the normal that points up: the words do not sit on the line)
	side := normal.y > 0 ? -normal : normal
	at := (a + b) / 2 + side * fs * 1.4 - box / 2
	at.x = clamp(at.x, win.min.x, max(win.max.x - box.x, win.min.x))
	at.y = clamp(at.y, win.min.y, max(win.max.y - box.y, win.min.y))
	draw.rect(dc, {at, at + box}, {0, 0, 0, 0.8}, fs * 0.3)
	draw.text(dc, d.font, fs, {at.x + fs * 0.5, at.y + fs * 1.15}, {1, 1, 1, 1}, d.measure)
}

// `p` kept inside `r`.
@(private = "file")
clamp_into :: proc(p: [2]f32, r: draw.Rect) -> [2]f32 {
	return {clamp(p.x, r.min.x, r.max.x), clamp(p.y, r.min.y, r.max.y)}
}

// The grips of what is chosen: a square at each corner and at the middle of each edge.
@(private = "file")
overlay_handles :: proc(d: ^Overlay_Draw, dc: ^draw.Context, l: draw.Rect) {
	side := math.round(HANDLE_PX * d.win_scale)
	half := side / 2
	line := max(math.round(d.win_scale), 1)
	mid := (l.min + l.max) / 2
	at := [8][2]f32{
		l.min, {mid.x, l.min.y}, {l.max.x, l.min.y},
		{l.min.x, mid.y}, {l.max.x, mid.y},
		{l.min.x, l.max.y}, {mid.x, l.max.y}, l.max,
	}
	for c in at {
		r := draw.Rect{c - {half, half}, c - {half, half} + {side, side}}
		draw.rect(dc, r, {1, 1, 1, 1})
		draw.rect(dc, r, {0, 0, 0, 0.7}, 0, line)
	}
}

// Near the pointer: the pixels around it enlarged, a cross on the one under it, and the position or the size.
@(private = "file")
overlay_magnifier :: proc(d: ^Overlay_Draw, dc: ^draw.Context, win: draw.Rect) {
	s := d.win_scale
	side := f32(2 * MAGNIFIER_SIDE_PX + 1)
	box := side * MAGNIFIER_ZOOM * s   // (window pixels)
	p := to_window(d, {d.pointer.x, d.pointer.y, 1, 1}).min
	at := p + {MAGNIFIER_GAP_PX * s, MAGNIFIER_GAP_PX * s}
	// (kept inside the window: it flips to the other side of the pointer near an edge)
	if at.x + box > win.max.x { at.x = p.x - MAGNIFIER_GAP_PX * s - box }
	if at.y + box > win.max.y { at.y = p.y - MAGNIFIER_GAP_PX * s - box }
	dst := draw.Rect{at, at + {box, box}}
	src := to_picture(d, {d.pointer.x - MAGNIFIER_SIDE_PX, d.pointer.y - MAGNIFIER_SIDE_PX, i32(side), i32(side)})
	draw.rect(dc, dst, {0, 0, 0, 1})
	draw.image(dc, d.tex, dst, src)
	cell := MAGNIFIER_ZOOM * s
	c := at + {MAGNIFIER_SIDE_PX * cell, MAGNIFIER_SIDE_PX * cell}
	draw.rect(dc, {c, c + {cell, cell}}, {1, 1, 1, 0.9}, 0, max(math.round(s), 1))
	draw.rect(dc, dst, {1, 1, 1, 0.6}, 0, max(math.round(s), 1))
	if d.label != "" {
		fs := d.font_size
		strip := draw.Rect{{dst.min.x, dst.max.y}, {dst.max.x, dst.max.y + fs * 1.6}}
		draw.rect(dc, strip, {0, 0, 0, 0.8})
		x := dst.min.x + fs * 0.5
		if d.has_swatch {
			// (the colour taken, as a square before its words)
			sw := draw.Rect{{x, strip.min.y + fs * 0.3}, {x + fs, strip.min.y + fs * 1.3}}
			c := d.swatch
			draw.rect(dc, sw, draw.srgb(f32(c.r) / 255, f32(c.g) / 255, f32(c.b) / 255))   // (a pixel's values are sRGB)
			draw.rect(dc, sw, {1, 1, 1, 0.8}, 0, max(math.round(s), 1))
			x += fs * 1.5
		}
		draw.text(dc, d.font, fs, {x, dst.max.y + fs * 1.15}, {1, 1, 1, 1}, d.label)
	}
}
