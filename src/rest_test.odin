package cliche

// GPU device at rest (src/md/features/device-rest.md): hiding the last window releases the graphics device and drops
// VRAM; waking recreates the editor's picture, pasted images, blurred copies and the overlay's desktop texture cleanly.

import "core:slice"
import "core:testing"
import "core:time"
import config "gt:config"
import host "gt:host"
import "gt:platform"
import prefs_page "gt:prefs_page"
import "gt:render"
import "gt:ui"

@(private = "file") REST_TEST_BOUND :: 20 * time.Second

@(private = "file")
make_test_rgba :: proc(w, h: int, r0, g0, b0: u8) -> []u8 {
	out := make([]u8, w * h * 4)
	for y in 0 ..< h {
		for x in 0 ..< w {
			i := (y * w + x) * 4
			out[i + 0] = r0 + u8((x * 3) & 0x3F)
			out[i + 1] = g0 + u8((y * 5) & 0x3F)
			out[i + 2] = b0
			out[i + 3] = 255
		}
	}
	return out
}

@(test)
gpu_rest_recreates_editor_and_overlay_textures :: proc(t: ^testing.T) {
	if !render.REST_SUPPORTED { return }

	app := new(App)
	defer free(app)
	app.shared.rest_after = 30 * time.Millisecond
	app.prefs = config.prefs_make()
	prefs_register(&app.prefs)
	app.settings = prefs_read(&app.prefs)
	app.flow = Flow_Idle{}
	app.record = Record_Idle{}
	app_keymap_start(app)
	prefs_page.themes_file_init(&app.themes_file, "", themes())
	licence_init(app, memory = true)
	prefs_page.install_init(&app.install, &app.prefs, setup_options())
	views_start(app, "")
	defer {
		overlay_destroy(app)
		if app.has_desktop { desktop_free(&app.desktop) }
		ui.views_destroy(&app.views)
		settings_free(&app.settings)
		ui.keymap_destroy(&app.keymap)
		config.prefs_destroy(&app.prefs)
		delete(app.editors)
		delete(app.wakes)
		delete(app.standards)
		ui.chores_stop()
		prefs_page.themes_file_destroy(&app.themes_file)
		licence_destroy(app)
	}

	ed := editor_open(app, headless = true)
	if !testing.expect(t, ed != nil, "headless editor opens") { return }
	defer editor_dispose(ed)

	// 1. Open a picture, paste an image and attach a blurred copy; draw and snapshot before rest.
	shot1 := Shot{rgba = make_test_rgba(96, 64, 180, 40, 30), size = {96, 64}, source = .Region, scale = 1}
	if !testing.expect(t, editor_open_shot(ed, shot1), "editor opens shot") { return }
	sticker := make_test_rgba(24, 24, 20, 190, 90)
	defer delete(sticker)
	editor_image_add(ed, sticker, {24, 24}, {48, 32})

	blur_style := ed.model.styles[.Blur]
	blur_px := edit_blur_px(&ed.model.doc, blur_style)
	edit_add(&ed.model, {kind = .Blur, a = {8, 8}, b = {40, 36}, style = blur_style})
	append(&ed.blurs, Edit_Blur{
		radius = blur_px,
		cell   = max(blur_px / EDIT_BLUR_DOWN, 1),
		size   = {24, 16},
		rgba   = make_test_rgba(24, 16, 40, 80, 190),
	})

	for _ in 0 ..< 4 { ed.host.settle = 1; host.host_frame(&ed.host) }
	testing.expect(t, render.has_device(&app.shared.r), "device active while editor shows")
	testing.expect(t, ed.tex.texture != 0, "editor picture texture created on draw")
	testing.expect(t, len(ed.images) == 1 && ed.images[0].tex != 0, "pasted image texture created on draw")
	testing.expect(t, len(ed.blurs) == 1 && ed.blurs[0].tex != 0, "blur texture created on draw")
	before := slice.clone(render.read_pixels(&app.shared.r, context.temp_allocator))
	defer delete(before)

	// 2. Direct rest and wake must reproduce the exact same frame across all three Kept_Textures.
	testing.expect(t, host.rest(&app.shared), "host.rest releases device")
	testing.expect(t, render.resting(&app.shared.r), "renderer reports resting")
	testing.expect(t, !render.has_device(&app.shared.r), "no GPU device while resting")
	render.wake(&app.shared.r)
	for _ in 0 ..< 3 { ed.host.settle = 1; host.host_frame(&ed.host) }
	testing.expect(t, render.has_device(&app.shared.r), "device recreated after wake")
	testing.expect(t, !render.resting(&app.shared.r), "renderer awake")
	after_rest := render.read_pixels(&app.shared.r, context.temp_allocator)
	testing.expect(t, len(after_rest) == len(before) && slice.equal(after_rest, before), "pixels match after rest")

	// 3. Hiding the editor drops its GPU textures immediately and triggers automatic rest after rest_after.
	editor_close(ed)
	testing.expect_value(t, ed.tex.texture, render.Texture(0))
	testing.expect_value(t, len(ed.images), 0)
	testing.expect_value(t, len(ed.blurs), 0)
	began := time.tick_now()
	for !render.resting(&app.shared.r) && time.tick_since(began) < REST_TEST_BOUND {
		platform.wait_event(ed.host.win, 0)
	}
	testing.expect(t, render.resting(&app.shared.r), "hidden editor rests automatically after rest_after")
	testing.expect(t, !render.has_device(&app.shared.r), "no GPU device after automatic rest")

	// 4. Opening a new picture while resting wakes the device and uploads cleanly on draw.
	shot2 := Shot{rgba = make_test_rgba(96, 64, 30, 60, 180), size = {96, 64}, source = .Region, scale = 1}
	if !testing.expect(t, editor_open_shot(ed, shot2), "editor opens second shot while resting") { return }
	woke := time.tick_now()
	for render.resting(&app.shared.r) && time.tick_since(woke) < REST_TEST_BOUND {
		ed.host.settle = 1
		host.host_frame(&ed.host)
	}
	for _ in 0 ..< 3 { ed.host.settle = 1; host.host_frame(&ed.host) }
	testing.expect(t, render.has_device(&app.shared.r), "device active for second shot")
	testing.expect(t, ed.tex.texture != 0, "second shot texture uploaded after rest")
	shot2_pixels := slice.clone(render.read_pixels(&app.shared.r, context.temp_allocator))
	defer delete(shot2_pixels)
	testing.expect(t, !slice.equal(shot2_pixels, before), "second shot draws its own picture")

	// 5. Same-size pixel mutation (editor_picture_show) releases Kept_Texture and uploads new pixels.
	mutated := make_test_rgba(96, 64, 180, 170, 20)
	editor_picture_show(ed, mutated, {96, 64}, nil)
	testing.expect_value(t, ed.tex.texture, render.Texture(0))
	for _ in 0 ..< 3 { ed.host.settle = 1; host.host_frame(&ed.host) }
	testing.expect(t, ed.tex.texture != 0, "mutated picture re-uploaded")
	mutated_frame := render.read_pixels(&app.shared.r, context.temp_allocator)
	testing.expect(t, !slice.equal(mutated_frame, shot2_pixels), "mutated picture changes rendered frame")

	// 6. Overlay desktop texture handles non-tight row stride, re-uploads after rest, and drops on hide.
	stride := 80 // 16 * 4 = 64 bytes tight; 80 bytes tests row padding
	ov_pixels := make([]u8, 16 * stride)
	for y in 0 ..< 16 {
		for x in 0 ..< 16 {
			i := y * stride + x * 4
			ov_pixels[i + 0], ov_pixels[i + 1], ov_pixels[i + 2], ov_pixels[i + 3] = 200, 100, 50, 255
		}
	}
	app.desktop.frame = {width = 16, height = 16, stride = i32(stride), pixels = ov_pixels, order = .RGBA, allocator = context.allocator}
	app.has_desktop = true
	t1 := overlay_texture(app, &app.shared.r)
	testing.expect(t, t1 != 0, "overlay texture created with non-tight stride")
	testing.expect(t, app.overlay.tex_uploaded, "overlay texture marked uploaded")
	gen1 := app.overlay.tex_gen
	testing.expect(t, host.rest(&app.shared), "rest advances device generation for overlay")
	for _ in 0 ..< 2 { ed.host.settle = 1; host.host_frame(&ed.host) }
	testing.expect(t, app.shared.r.device_generation != gen1, "device generation changed")
	t2 := overlay_texture(app, &app.shared.r)
	testing.expect_value(t, t2, t1)
	testing.expect_value(t, app.overlay.tex_gen, app.shared.r.device_generation)
	overlay_texture_drop(app)
	testing.expect_value(t, app.overlay.tex, render.Texture(0))
	testing.expect(t, !app.overlay.tex_uploaded, "overlay texture cleared on drop")
}
