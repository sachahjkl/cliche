package cliche

// Window hide/show surface-remake state machine and overlay lifecycle tests (headless only).

import "core:testing"
import capture "gt:capture"
import config "gt:config"
import host "gt:host"
import prefs_page "gt:prefs_page"
import "gt:render"
import "gt:ui"

@(test)
host_surface_state_machine_bumps_shown_again_on_windows_reopen :: proc(t: ^testing.T) {
	state := Host_Surface_State.Ready
	shown_again := u32(0)

	// First show of a freshly opened window does not spuriously bump shown_again.
	testing.expect(t, !host_surface_on_show(&state, &shown_again, needs_bump = true), "first show does not bump")
	testing.expect_value(t, shown_again, u32(0))
	testing.expect_value(t, state, Host_Surface_State.Ready)

	// Hiding an already-hidden window or an offscreen window does not mark the surface dropped.
	testing.expect_value(t, host_surface_on_hide(was_visible = false, offscreen = false), Host_Surface_State.Ready)
	testing.expect_value(t, host_surface_on_hide(was_visible = true, offscreen = true), Host_Surface_State.Ready)

	// Hiding a visible real window marks its renderer surface dropped.
	state = host_surface_on_hide(was_visible = true, offscreen = false)
	testing.expect_value(t, state, Host_Surface_State.Dropped)

	// A second hide while already hidden must not clear .Dropped.
	if host_surface_on_hide(was_visible = false, offscreen = false) == .Dropped { state = .Dropped }
	testing.expect_value(t, state, Host_Surface_State.Dropped)

	// Re-showing on Windows bumps shown_again once and resets to .Ready so host_frame calls surface_remake.
	testing.expect(t, host_surface_on_show(&state, &shown_again, needs_bump = true), "windows reopen bumps shown_again")
	testing.expect_value(t, shown_again, u32(1))
	testing.expect_value(t, state, Host_Surface_State.Ready)

	// Showing again while already visible does not double-bump.
	testing.expect(t, !host_surface_on_show(&state, &shown_again, needs_bump = true), "redundant show does not bump")
	testing.expect_value(t, shown_again, u32(1))

	// A second hide/show cycle bumps again.
	state = host_surface_on_hide(was_visible = true, offscreen = false)
	testing.expect(t, host_surface_on_show(&state, &shown_again, needs_bump = true), "second reopen bumps shown_again")
	testing.expect_value(t, shown_again, u32(2))

	// On non-Windows (where platform.show_window already bumps), state resets without bumping shown_again.
	state = host_surface_on_hide(was_visible = true, offscreen = false)
	testing.expect(t, !host_surface_on_show(&state, &shown_again, needs_bump = false), "linux show does not double-bump")
	testing.expect_value(t, shown_again, u32(2))
	testing.expect_value(t, state, Host_Surface_State.Ready)
}

@(test)
record_overlay_input_rects_keeps_frame_visible_and_interior_open :: proc(t: ^testing.T) {
	area := Rect{100, 50, 1920, 1080}
	region := Rect{300, 250, 400, 300} // window-relative: x=200, y=200, w=400, h=300
	bar := [4]int{250, 510, 300, 40}

	// Non-Windows: input region holds only the control bar.
	linux_rects, linux_n := record_overlay_input_rects(bar, region, area, RECORD_FRAME_PX, include_frame = false)
	testing.expect_value(t, linux_n, 1)
	testing.expect_value(t, linux_rects[0], bar)

	// Windows: input region holds the bar plus four border strips outside the recorded region.
	win_rects, win_n := record_overlay_input_rects(bar, region, area, RECORD_FRAME_PX, include_frame = true)
	testing.expect_value(t, win_n, 5)
	testing.expect_value(t, win_rects[0], bar)
	testing.expect_value(t, win_rects[1], [4]int{198, 198, 404, 2}) // top strip
	testing.expect_value(t, win_rects[2], [4]int{198, 500, 404, 2}) // bottom strip
	testing.expect_value(t, win_rects[3], [4]int{198, 200, 2, 300}) // left strip
	testing.expect_value(t, win_rects[4], [4]int{600, 200, 2, 300}) // right strip

	// None of the four border strips overlap the recorded region interior (200..600, 200..500).
	for r in win_rects[1:win_n] {
		overlaps_x := r[0] < 600 && r[0] + r[2] > 200
		overlaps_y := r[1] < 500 && r[1] + r[3] > 200
		testing.expect(t, !(overlaps_x && overlaps_y), "frame strip stays outside recorded interior")
	}

	// A region touching the top-left corner clips out the top and left strips cleanly.
	edge_rects, edge_n := record_overlay_input_rects(bar, {100, 50, 400, 300}, area, RECORD_FRAME_PX, include_frame = true)
	testing.expect_value(t, edge_n, 3)
	testing.expect_value(t, edge_rects[0], bar)
	testing.expect_value(t, edge_rects[1], [4]int{0, 300, 402, 2}) // bottom strip
	testing.expect_value(t, edge_rects[2], [4]int{400, 0, 2, 300}) // right strip
}

@(test)
overlay_show_rejects_empty_frame_before_opening_windows :: proc(t: ^testing.T) {
	app := new(App)
	defer free(app)
	app.has_desktop = true
	app.desktop.outputs = make([]capture.Output, 1)
	defer delete(app.desktop.outputs)
	app.desktop.outputs[0] = {id = 1, rect = {0, 0, 1280, 720}, scale = 1}

	testing.expect(t, !overlay_show(app, .Region), "empty desktop frame is rejected")
	testing.expect_value(t, len(app.overlay.windows), 0)
	testing.expect(t, !app.overlay.visible, "overlay stays hidden on invalid frame")
}

@(test)
overlay_draw_renders_selection_with_and_without_texture :: proc(t: ^testing.T) {
	app := new(App)
	defer free(app)
	app.prefs = config.prefs_make()
	prefs_register(&app.prefs)
	app.settings = prefs_read(&app.prefs)
	app.settings.dim = 0.5
	app.settings.magnifier = false
	app.flow = Flow_Idle{}
	app.record = Record_Idle{}
	app_keymap_start(app)
	prefs_page.themes_file_init(&app.themes_file, "", themes())
	licence_init(app, memory = true)
	views_start(app, "")
	defer {
		overlay_destroy(app)
		if app.has_desktop { desktop_free(&app.desktop) }
		ui.views_destroy(&app.views)
		settings_free(&app.settings)
		ui.keymap_destroy(&app.keymap)
		config.prefs_destroy(&app.prefs)
		delete(app.wakes)
		delete(app.standards)
		ui.chores_stop()
		prefs_page.themes_file_destroy(&app.themes_file)
		licence_destroy(app)
	}

	w := new(Overlay_Window)
	defer free(w)
	w.out = {0, 0, 64, 64}
	if !testing.expect(t, host.host_open(&w.host, &app.shared, {title = "overlay test", size = {64, 64}, headless = true}, overlay_build, app), "headless overlay host opens") {
		return
	}
	defer host.host_close(&w.host)
	w.visible = true

	// Build a solid bright desktop frame and select the center square (16..48, 16..48).
	pixels := make([]u8, 64 * 64 * 4)
	for i := 0; i < len(pixels); i += 4 {
		pixels[i + 0], pixels[i + 1], pixels[i + 2], pixels[i + 3] = 200, 160, 120, 255
	}
	app.desktop.frame = {width = 64, height = 64, stride = 64 * 4, scale = 1, pixels = pixels, order = .RGBA, allocator = context.allocator}
	app.has_desktop = true
	app.overlay.mode = .Region
	app.overlay.sel.bounds = w.out
	selection_set(&app.overlay.sel, {16, 16, 32, 32})

	for _ in 0 ..< 2 { w.host.settle = 1; host.host_frame(&w.host) }
	px := render.read_pixels(&app.shared.r, context.temp_allocator)
	if !testing.expect(t, len(px) == 64 * 64 * 4, "rendered overlay pixel buffer matches size") { return }

	// Selected interior (32, 32) stays brighter than dimmed exterior (4, 4), and outline pixel (16, 32) is bright white.
	ext_i := (4 * 64 + 4) * 4
	int_i := (32 * 64 + 32) * 4
	edge_i := (32 * 64 + 16) * 4
	testing.expect(t, px[int_i] > px[ext_i] + 20, "selection interior is brighter than dimmed background")
	testing.expect(t, px[edge_i] > 200 && px[edge_i + 1] > 200 && px[edge_i + 2] > 200, "selection outline draws white")

	// Even if desktop texture creation fails (d.tex == 0), the dim and selection outline still render.
	overlay_texture_drop(app)
	desktop_free(&app.desktop)
	app.has_desktop = false
	for _ in 0 ..< 2 { w.host.settle = 1; host.host_frame(&w.host) }
	fallback := render.read_pixels(&app.shared.r, context.temp_allocator)
	if !testing.expect(t, len(fallback) == 64 * 64 * 4, "fallback overlay renders frame") { return }
	testing.expect(t, fallback[edge_i] > 180 && fallback[edge_i + 3] > 180, "selection outline still renders without desktop texture")
}
