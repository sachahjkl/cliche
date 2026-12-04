package cliche

// The running cliche: one process for the session, in the notification area. What it holds at rest is small: a window
// that is never shown (the anchor: the tray icon, the notifications, the hotkeys and the clipboard are a window's), the
// worker's thread with the capture session, and the thread that hears other starts. The renderer is made at the first
// window that needs one (the overlay of a region, the main window), and that window is then hidden, not closed, so that
// it comes back at once.
//
// The windows: the region's overlay (overlay.odin), the main window with the history, the workflows and the settings
// (history_view.odin, workflow_view.odin, settings_view.odin), the editors, one per picture (editor.odin), and the record
// overlay over the other programs while a recording is ready or runs (record_overlay.odin).
//
// A capture's picture goes to a run of the workflow its trigger runs (workflow_app.odin): the flow of the capture ends
// there, and the run goes on beside the next captures.
//
// The loop, on the interface's thread:
//   wait     the shown windows' frames (host.hosts_wait), or the anchor alone when none is shown
//   read     the anchor's events (hotkeys), the commands of other starts, the tray, the worker's results
//   frames   a frame of each shown window
// Every other thread wakes it through app_wake: the waits end on a wake of any of the windows.

import "core:fmt"
import "core:log"
import "core:slice"
import "core:strings"
import "core:sync"
import capture "gt:capture"
import config "gt:config"
import host "gt:host"
import i18n "gt:i18n"
import instance "gt:instance"
import shortcuts "gt:shortcuts"
import "gt:platform"
import "gt:render"
import prefs_page "gt:prefs_page"
import crash_bar "gt:crash_bar"
import "gt:ui"

// cliche's own texts in each language it has (i18n/<language>.txt, written by `clichetool i18n <language>`).
PROGRAM_CATALOGUES :: []i18n.Catalog{{"fr", #load("../i18n/fr.txt", string)}}

// The tray menu's items. The first eleven are Shortcut_Action's, in its order.
Tray_Item :: enum { None, Screen, Region, Record, Record_Gif, Window, Ocr, Qr, All_Screens, Last_Region, Color, Ruler, Edit, Record_Start, Record_Stop, Record_Cancel, History, Workflows, Settings, About, Quit, Upload_Clipboard, Upload_File, Auto_Capture, Scrolling_Capture }

// What the rectangle chosen on the region's overlay is for: a picture of it, a recording's region (record_app.odin),
// or the page a scrolling capture scrolls (scrolling_capture.odin).
Region_Use :: enum u8 { Picture, Record, Scroll }

// The ids of the tray's recent entries: TRAY_RECENT_ID + their place in App.tray_recent (past Tray_Item's).
TRAY_RECENT_ID :: 1000

// A command another start handed over (token owned), or an auto capture's tick (`auto_generation`: its run's; 0 for
// the others).
Inbox_Item :: struct { verb: Verb, token: string, auto_generation: u64 }

App :: struct {
	prefs:      config.Prefs,
	prefs_writer: config.User_Writer,                      // the preferences' file, written off this thread
	settings:   Settings,
	crash_settings: Crash_Settings,                        // what a crash report says of the preferences
	anchor:     ^platform.Window,
	tray:       ^platform.Tray,
	server:     ^instance.Server,
	worker:     Worker,
	inbox_lock: sync.Mutex,
	inbox:      [dynamic]Inbox_Item,                       // guarded by `inbox_lock`
	wake_lock:  sync.Mutex,
	wakes:      [dynamic]^platform.Window,                 // guarded by `wake_lock`: every open window (app_wake)
	shared:     host.Shared,                               // the renderer, from the first window that needs it
	views:      ui.Views,                                  // views.odin: the dialogs and panes of every window
	overlay:    Overlay,                                   // overlay.odin
	history_window: History_Window,                        // history_view.odin: the main window, with the settings
	editors:    [dynamic]^Editor,                          // editor.odin: one per picture, and one kept hidden for the next
	editor_next_id: u64,
	record_overlay: Record_Overlay,                        // record_overlay.odin
	pins:       [dynamic]^Pin,                             // pin.odin: the pictures pinned over the other windows
	pin_loads:  [dynamic]^Pin_Load,                        // the files being read for a pin (pin_picture)
	pin_fallback_said: bool,                               // said once: no window stays on top on this desktop
	ahead:      host.Ahead,                                // an editor opened ahead (app_prewarm)
	notice_entry: u64,                                     // the history's entry of the last notification (a click shows it)

	flow:       Flow,                                      // flow.odin
	desktop:    Result_Desktop,                            // the region's desktop, from Selecting to its cut (owned)
	has_desktop: bool,
	capture_target: Capture_Target,                        // what started this capture: its workflow runs on its picture
	capture_use: Region_Use,                               // what this capture's rectangle is for
	last_region: Rect,                                     // the rectangle chosen last on the overlay (Source.Last_Region)
	has_last_region: bool,
	countdown_shown: bool,                                 // a capture's countdown is said now (Result_Countdown)
	workflows:  Workflows,                                 // workflow.odin, workflow_store.odin
	workflows_loaded: bool,
	workflows_problem: string,                             // why the file was not used (owned; "" none)
	workflows_save_due: bool,                              // a change is not written yet
	runs:       [dynamic]^Run,                             // the runs in flight (workflow_app.odin)
	run_next_id: u64,
	desk:       Workflow_Desk,                             // the runs' questions, the clipboard's read, the files chosen (workflow_app.odin)
	record:     Record_Flow,                               // the recording's state (record.odin)
	recorder:   Recorder,                                  // its thread, while one runs
	record_region: Rect,                                   // its region, logical
	record_output: Rect,                                   // the output that holds it, logical (the record overlay covers it)
	uploaders:  Result_Uploaders,                          // the uploaders found, for the settings (owned)
	token:      string,                                    // the activation token of the next window shown (owned)
	backend:    capture.Backend,                           // the session's, once open
	announcer:  ui.Announcer,                              // where cliche says what it did (general.messages): app_announce
	standards:  [dynamic]^prefs_page.Standard_Watch,       // the toolkit's standard settings on each open window (app_standard_follow)
	keymap:     ui.Keymap,                                 // the person's keys and aliases, every window's (keys.custom, keys.aliases)
	themes_file: prefs_page.Themes_File,                   // cliche's themes, then the user's own (themes.txt beside the preferences)
	licence:    prefs_page.Licence,                        // licence.odin: the settings' Licence page
	shortcuts:  ^shortcuts.Service,                        // shortcuts.odin
	shortcuts_bound: [Shortcut_Action]string,              // the keys the service was given last (owned)
	shortcuts_workflows: [dynamic]Bound_Workflow,          // the workflows' own keys the service was given last (owned)
	shortcuts_workflows_version: u64,                      // the workflows' version they were read at
	tray_keys:  [Shortcut_Action]string,                   // the keys the tray's menu shows (owned): built again when they change
	tray_edit_keys: string,                                // the keys of "Capture a region and edit": its workflow's own (owned)
	tray_menu:  Tray_Menu,                                 // the menu shown
	tray_auto:  Tray_Auto,                                 // its auto capture's item as shown
	auto_capture: Auto_Capture,                            // auto_capture.odin: its current run and generation
	scroll:     Scroll_Run,                                // scrolling_capture.odin: the scrolling capture's state
	scroll_rect: Rect,                                     // its page, logical
	scroll_escape: bool,                                   // Escape is its hotkey now (SCROLL_ESCAPE_HOTKEY)
	scroll_wheel_known, scroll_wheel_ok: bool,             // whether the wheel can be turned here, once a start asked
	tray_scroll: bool,                                     // the tray's item shows a scrolling capture going
	tray_language: u32,                                    // i18n.version() of its texts: the system keeps what it was given
	tray_recent: [TRAY_RECENT_MAX]u64,                     // the history's entries its Recent submenu shows (0: none), newest first
	tray_recent_version: u64,                              // the history's version they were read at (+1: 0 is "never")
	default_folder: string,                                // where screenshots go when save.folder is empty (the worker's, owned)
	integrated: [2]bool,                                   // general.menu and general.autostart as applied last
	install:    prefs_page.Install,                        // the install: its offer, its dialog, the settings' page (integration.odin)
	changelog:  prefs_page.Changelog,                       // What's new: CHANGELOG.md on a page of the settings, said once after an update
	crash_bar:  crash_bar.Bar,                             // the last session's crash, said at the top of the main window
	updates:    Updates,                                   // the Updater and the restart it asks (updates.odin)
	quit:       bool,
}

// False: no window can be opened here, nothing ran.
app_run :: proc(prefs: ^config.Prefs, owner: instance.Owner, first: Command) -> bool {
	app := new(App)
	defer free(app)
	app.prefs = prefs^
	prefs^ = {}
	app.settings = prefs_read(&app.prefs)
	prefs_page.install_init(&app.install, &app.prefs, setup_options(), &app.announcer)
	app.flow = Flow_Idle{}
	app.record = Record_Idle{}
	app_keymap_start(app)

	// (this process is the one that runs: its log and its crash reports, before any thread starts, so that each has them;
	// the settings a report gives are read first)
	crash_settings_keep(&app.crash_settings, &app.prefs)
	program := host.program_start({name = APP_NAME, folder = APP_FOLDER, version = APP_VERSION, quiet = !ODIN_DEBUG, settings = {crash_settings_text, &app.crash_settings}})
	context.logger = program.logger
	// (here: the language is a setting, read above, and its unreadable lines go to the log, installed above; every text
	// shown, the tray's menu and the default workflows' names included, is made below)
	prefs_page.language_start(&app.prefs, PROGRAM_CATALOGUES)
	// (said in a bar at the top of the main window when it shows: cliche starts in the notification area)
	crash_bar.init(&app.crash_bar, program.last_crash)

	platform.set_app_id(APP_NAME)
	platform.notify_set_app({name = APP_TITLE})
	app.anchor = platform.open_window(APP_TITLE, {1, 1})
	if app.anchor == nil {
		log.error("no window can be opened here")
		app_free(app)
		context.logger = {}
		host.program_end(&program)
		return false
	}
	app_wake_add(app, app.anchor)
	worker_start(&app.worker, app_wake, app)
	// (opened now, on the worker: the first capture does not wait for the compositor's protocols)
	worker_send(&app.worker, Job_Open{})
	config.user_writer_start(&app.prefs_writer, &app.prefs, prefs_file())
	prefs_page.themes_file_init(&app.themes_file, themes_file(), themes())
	licence_init(app)
	// (before any window: the views' memory read here, written on its own thread from now on)
	views_start(app, views_path())
	history_start(app)
	workflows_start(app)
	app.server = instance.serve_start(owner, app_message, app)
	app.announcer = {mode = prefs_page.announce_mode(&app.prefs), window = app.anchor}
	app_tray_open(app)
	app_shortcuts_start(app)
	app_integrate(app, force = true)
	updates_start(app)
	app_command(app, first.verb, first.token)

	for !app.quit {
		app_prewarm(app)
		app_wait(app)
		app_anchor_events(app)
		app_inbox(app)
		app_tray(app)
		app_results(app)
		workflow_files_take(app)
		app_shortcuts_take(app)
		app_record_messages(app)
		app_tray_follow(app)
		app_frames(app)
		app_prefs_save(app)
		updates_follow(app)
	}

	// (not waited for: once the stop returns its thread posts nothing more and touches nothing of the app, so the inbox
	// and the app may go while it ends by itself)
	auto_capture_stop(&app.auto_capture)
	instance.serve_stop(app.server)
	updates_stop(app)   // (its news wakes the windows: before they go)
	app_shortcuts_stop(app)
	recorder_join(&app.recorder)   // (a recording running is stopped, its file closed)
	workflows_save(app)   // (a change still waiting for the end of its gesture)
	worker_stop(&app.worker)   // (before the desktop goes: a cut may be reading it)
	workflows_stop(app)   // (after the worker: its jobs held the runs' pictures)
	if !config.user_writer_stop(&app.prefs_writer, &app.prefs) { log.errorf("%s cannot be written", prefs_file()) }
	if app.has_desktop { desktop_free(&app.desktop) }
	app_windows_close(app)
	// (the instance is let go above: the installed copy the install's dialog opened is the running cliche now)
	prefs_page.install_launch(&app.install)
	// (after every window: a task's result has no window to go to now; the editors' reads end before app is freed)
	ui.chores_stop()
	// (no task holds them any more)
	prefs_page.themes_file_destroy(&app.themes_file)
	licence_destroy(app)
	platform.destroy_window(app.anchor)   // (its tray icon with it)
	// (the instance is let go, the tray icon gone: the new cliche, an update or Restart now, takes their place)
	updates_launch(app)
	app_free(app)
	context.logger = {}
	host.program_end(&program)
	return true
}

@(private = "file")
app_free :: proc(app: ^App) {
	for item in app.inbox { delete(item.token) }
	delete(app.inbox)
	delete(app.token)
	for k in app.shortcuts_bound { delete(k) }
	for k in app.tray_keys { delete(k) }
	delete(app.tray_edit_keys)
	uploaders_result_free(&app.uploaders)
	delete(app.default_folder)
	settings_free(&app.settings)
	ui.keymap_destroy(&app.keymap)
	config.prefs_destroy(&app.prefs)
	delete(app.wakes)
}

// Every table's ids, before any window reads a key: a person's key on an id not known yet would take no chord, and the
// command's own key would act once. The texts themselves come with each window's standard watch (app_standard_follow).
app_keymap_start :: proc(app: ^App) {
	ui.keymap_known(&app.keymap, slice.enumerated_array(&HISTORY_ACTIONS))
	ui.keymap_known(&app.keymap, slice.enumerated_array(&SETTINGS_ACTIONS))
	ui.keymap_known(&app.keymap, slice.enumerated_array(&WORKFLOW_ACTIONS))
	ui.keymap_known(&app.keymap, slice.enumerated_array(&EDITOR_ACTIONS))
}

// An editor opened hidden before the first picture, when a screenshot's workflow opens one (Annotate): its window, its
// surface and the graphics driver are then ready, and a shortcut shows it at once (editor_take). The toolkit's
// host.ahead_due makes the driver on a thread first (its end wakes this loop) and says once when to open it.
@(private = "file")
app_prewarm :: proc(app: ^App) {
	if len(app.editors) > 0 || !workflows_want_editor(app) { return }
	if host.ahead_due(&app.ahead, &app.shared, app_wake, app) { _ = editor_open(app, headless = false) }
}

// The shown windows' frames, else the anchor: what ends the wait is a wake of any window (app_wake), input, the tray.
@(private = "file")
app_wait :: proc(app: ^App) {
	shown := make([dynamic]^host.Host, 0, 4, context.temp_allocator)
	for w in app.overlay.windows { if w.visible { append(&shown, &w.host) } }
	if app.history_window.visible { append(&shown, &app.history_window.host) }
	for ed in app.editors { if ed.visible { append(&shown, &ed.host) } }
	if app.record_overlay.visible { append(&shown, &app.record_overlay.host) }
	pins_shown(app, &shown)
	if len(shown) > 0 { host.hosts_wait(shown[:]) } else { platform.wait_event(app.anchor, 0) }
}

// A frame of each shown window, then what it decided. A close the system asked for is each window's close_asked: each of
// these windows is hidden or given up, never closed by the system.
@(private = "file")
app_frames :: proc(app: ^App) {
	if app.overlay.visible {
		overlay_prepare(app)
		for w in app.overlay.windows { if w.visible { host.host_frame(&w.host) } }
		overlay_after_frame(app)
	}
	if app.history_window.visible {
		host.host_frame(&app.history_window.host)
		history_after_frame(app)
	}
	// (by index: an editor's Done may open another editor, appended meanwhile; the pointers stay)
	for i := 0; i < len(app.editors); i += 1 {
		ed := app.editors[i]
		if !ed.visible { continue }
		host.host_frame(&ed.host)
		render.trace_mark("editor frame")
		editor_after_frame(ed)
	}
	editors_sweep(app)   // (after every frame: none of them is inside its own)
	if app.record_overlay.visible {
		host.host_frame(&app.record_overlay.host)
		record_overlay_after_frame(app)
	}
	pins_frame(app)
}

// The windows with a renderer close in the order the host asks: the renderer's own window last.
@(private = "file")
app_windows_close :: proc(app: ^App) {
	// (no other thread wakes a window about to go; the anchor goes after them)
	sync.mutex_lock(&app.wake_lock)
	clear(&app.wakes)
	sync.mutex_unlock(&app.wake_lock)
	overlay_destroy(app)
	// (the install's thread waited for while the main window's State is there)
	prefs_page.install_end(&app.install)
	prefs_page.changelog_destroy(&app.changelog)
	crash_bar.destroy(&app.crash_bar)
	// (after the last build, before any window's State goes: which views were open is written, their windows close)
	ui.views_destroy(&app.views)
	// (textures go while the renderer is there: before any host closes; the pins are never the renderer's own window)
	pins_close_all(app)
	history_window_free(app)
	for ed in app.editors { editor_destroy(ed) }
	hosts := make([dynamic]^host.Host, 0, 2 + len(app.overlay.windows) + len(app.editors), context.temp_allocator)
	for w in app.overlay.windows { append(&hosts, &w.host) }
	if app.history_window.opened { append(&hosts, &app.history_window.host) }
	for ed in app.editors { append(&hosts, &ed.host) }
	if app.record_overlay.opened { append(&hosts, &app.record_overlay.host) }
	for h in hosts { if app.shared.main != h { app_host_close(app, h) } }
	for h in hosts { if app.shared.main == h { app_host_close(app, h) } }
	overlay_free(app)
	for ed in app.editors {
		editor_free(ed)
		free(ed)
	}
	delete(app.editors)
	delete(app.standards)
}

// A window opened: the toolkit's standard settings apply to its interface now, then each one again as it changes
// (prefs_page.standard_watch). The renderer and the fonts are every window's: each watch gives them the same values.
app_standard_follow :: proc(app: ^App, h: ^host.Host) {
	ui.keymap_use(&h.state, &app.keymap)
	// (the title bar and the About modal draw it; three sizes cover the em sizes the settings allow)
	ui.set_logo(&h.state, {ICON_PNGS[1].png, ICON_PNGS[2].png, ICON_PNGS[3].png})
	w := new(prefs_page.Standard_Watch)
	prefs_page.standard_watch(w, &app.prefs, &h.state, {renderer = &app.shared.r, fonts = &app.shared.fonts, partial_redraw = &h.partial_redraw, pacer = &h.pacer, keymap = &app.keymap})
	append(&app.standards, w)
}

// A window about to close: its watch ends first (a change would reach a state that is gone), then the window.
app_host_close :: proc(app: ^App, h: ^host.Host) {
	for w, i in app.standards {
		if w.s != &h.state { continue }
		prefs_page.standard_unwatch(w)
		free(w)
		unordered_remove(&app.standards, i)
		break
	}
	host.host_close(h)
}

// Tracks whether host.host_hide dropped a window's renderer surface so its next show remakes it on Windows.
// Windows platform.hide_window/show_window do not bump Window.shown_again (written when only DXGI existed),
// so host_frame never calls render.surface_remake after hide+show. That leaves Vulkan windows with surface == 0
// (solid white on normal windows, blank on overlays) and stalls D3D12 windows hidden during the CPU stage.
Host_Surface_State :: enum u8 {
	Ready,
	Dropped,
}

// Pure transition when hiding a window: .Dropped when host_hide drops the renderer surface.
host_surface_on_hide :: proc(was_visible, offscreen: bool) -> Host_Surface_State {
	return was_visible && !offscreen ? .Dropped : .Ready
}

// Pure transition when showing a window: bumps `shown_again` once when a dropped surface must be remade.
host_surface_on_show :: proc(state: ^Host_Surface_State, shown_again: ^u32, needs_bump: bool) -> bool {
	if state^ != .Dropped { return false }
	state^ = .Ready
	if needs_bump && shown_again != nil {
		shown_again^ += 1
		return true
	}
	return false
}

// Hides `h` and records when host_hide drops its renderer surface.
app_host_hide :: proc(h: ^host.Host, surface: ^Host_Surface_State) {
	if h == nil || h.win == nil { return }
	if host_surface_on_hide(platform.is_window_visible(h.win), h.win.offscreen) == .Dropped {
		surface^ = .Dropped
	}
	host.host_hide(h)
}

// Shows `h`, bumping Window.shown_again on Windows when its surface was dropped so host_frame calls surface_remake.
app_host_show :: proc(h: ^host.Host, surface: ^Host_Surface_State) {
	if h == nil || h.win == nil { return }
	host_surface_on_show(surface, &h.win.shown_again, ODIN_OS == .Windows)
	host.host_show(h)
}

// Wakes the interface's loop, from any thread. Every open window is woken: on Linux the loop hears the wake of the one
// window it waits on (host.hosts_wait: the first shown), and which one that is changes from turn to turn.
app_wake :: proc(user: rawptr) {
	app := (^App)(user)
	sync.mutex_lock(&app.wake_lock)
	defer sync.mutex_unlock(&app.wake_lock)
	for w in app.wakes { platform.wake(w) }
}

// A window opened: other threads wake it from now on.
app_wake_add :: proc(app: ^App, w: ^platform.Window) {
	sync.mutex_lock(&app.wake_lock)
	defer sync.mutex_unlock(&app.wake_lock)
	append(&app.wakes, w)
}

// Before a window is destroyed: once this returns, no other thread wakes it (a wake under way ends first: the lock).
app_wake_remove :: proc(app: ^App, w: ^platform.Window) {
	sync.mutex_lock(&app.wake_lock)
	defer sync.mutex_unlock(&app.wake_lock)
	for x, i in app.wakes {
		if x == w { unordered_remove(&app.wakes, i); return }
	}
}

// A message of another start, or an installer's ping or quit (instance.MESSAGE_*), on the instance's thread: queued
// for the interface's, where a quit ends the loop as the Quit action does (a recording running is stopped at its end).
app_message :: proc(user: rawptr, message: []byte) {
	app := (^App)(user)
	c, ok := command_parse(string(message))
	if !ok { return }
	sync.mutex_lock(&app.inbox_lock)
	append(&app.inbox, Inbox_Item{verb = c.verb, token = strings.clone(c.token)})
	sync.mutex_unlock(&app.inbox_lock)
	app_wake(app)
}

app_inbox :: proc(app: ^App) {
	sync.mutex_lock(&app.inbox_lock)
	items := make([]Inbox_Item, len(app.inbox), context.temp_allocator)
	copy(items, app.inbox[:])
	clear(&app.inbox)
	sync.mutex_unlock(&app.inbox_lock)
	for item in items {
		// (a tick queued just before its run was stopped or replaced: the stop has the last word)
		stale := item.auto_generation != 0 && !auto_capture_current(&app.auto_capture, item.auto_generation)
		if !stale { app_command(app, item.verb, item.token) }
		delete(item.token)
	}
}

// Runs a command (`token` is not kept: a copy is).
app_command :: proc(app: ^App, verb: Verb, token: string) {
	if token != "" {
		delete(app.token)
		app.token = strings.clone(token)
	}
	switch verb {
	case .Ping:
	case .Region:   app_trigger(app, .Region)
	case .Screen:   app_trigger(app, .Screen)
	case .Window:   app_trigger(app, .Window)
	case .All_Screens: app_trigger(app, .All_Screens)
	case .Last_Region: app_trigger(app, .Last_Region)
	case .Color:    app_color_pick(app)
	case .Ruler:    app_ruler(app)
	case .Auto_Capture: app_auto_capture_toggle(app)
	case .Scrolling_Capture: app_scroll_toggle(app)
	case .Qr:       app_trigger(app, .Qr)
	case .Ocr:      app_trigger(app, .Ocr)
	case .Record:     app_record_trigger(app, .Mp4)
	case .Record_Gif: app_record_trigger(app, .Gif)
	case .Edit:     app_trigger(app, .Edit)
	case .Upload_Clipboard: workflow_from_clipboard(app)
	case .Upload_File: workflow_from_files(app)
	case .Workflows: workflows_show(app)
	case .History:  history_window_show(app)
	case .Settings: settings_show(app)
	case .Setup:    setup_show(app)
	case .Quit:     app.quit = true
	}
}

// The activation token for a window shown now ("" none; the caller owns it).
app_take_token :: proc(app: ^App) -> string {
	t := app.token
	app.token = ""
	return t
}

// Applies a flow event. False: it means nothing in the current state.
app_step :: proc(app: ^App, e: Flow_Event) -> bool {
	next, ok := flow_step(app.flow, e)
	if ok { app.flow = next }
	return ok
}

// A capture for `t`'s workflow starts. False: one is already being taken (one at a time).
app_trigger :: proc(app: ^App, t: Trigger) -> bool {
	return app_capture_start(app, TRIGGER_SOURCE[t], {trigger = t}, .Picture)
}

// A workflow's own shortcut: its Capture node's source, for that workflow. False: it is gone, or a capture is going on.
app_workflow_shortcut :: proc(app: ^App, workflow: u64) -> bool {
	wf := workflows_find(&app.workflows, workflow)
	if wf == nil { return false }
	return app_capture_start(app, capture_options(wf).source, {workflow = workflow}, .Picture)
}

// The screen's colour picker: the frozen desktop with its magnifier; a click copies the colour (app_color_picked).
app_color_pick :: proc(app: ^App) -> bool {
	return app_capture_start(app, .Color, {}, .Picture)
}

// The ruler: the frozen desktop, where a drag measures a line (ruler.odin); Escape ends it (app_region_cancelled).
app_ruler :: proc(app: ^App) -> bool {
	return app_capture_start(app, .Ruler, {}, .Picture)
}

// A capture of `source` starts: for the workflow of `target`, or for a rectangle with another `use` (a recording's
// region, a scrolling capture's page). The workflow's Capture node gives its delay and whether the pointer is in the
// picture.
app_capture_start :: proc(app: ^App, asked: Source, target: Capture_Target, use: Region_Use) -> bool {
	// (a scrolling capture is one capture while it runs: anything else would come into its frames)
	if use != .Scroll && scroll_busy(&app.scroll) { return false }
	// (the last region asked before there is one: the region overlay)
	source := source_resolve(asked, app.has_last_region)
	if !app_step(app, Flow_Trigger{source}) { return false }
	render.trace_start(SOURCE_NAMES[source])
	app.capture_target, app.capture_use = target, use
	// (a recording's region, a scrolling capture's page, a colour and the ruler: no workflow's options; a colour is read
	// without the pointer over it)
	wf := use == .Picture && source != .Color && source != .Ruler ? workflows_target(&app.workflows, target) : nil
	// (the renderer's device made while the desktop is read: the overlay's or editor's first show does not wait for the driver)
	if source in SOURCES_SELECTED || (wf != nil && workflow_has(wf, .Annotate)) {
		if app.shared.main == nil && render.device_preload_state() == .Not_Started {
			render.preload_device()
		} else if app.shared.main != nil && render.resting(&app.shared.r) {
			render.wake(&app.shared.r)
		}
	}
	o := wf != nil ? capture_options(wf) : Capture_Options{}
	worker_send(&app.worker, Job_Grab{source = source, delay_ms = o.delay_s * 1000, cursor = o.cursor, rect = app.last_region})
	return true
}

// A countdown's second, from the worker: said while the capture waits; withdrawn at 0, before the picture.
@(private = "file")
app_countdown :: proc(app: ^App, r: Result_Countdown) {
	if _, capturing := app.flow.(Flow_Capturing); !capturing { return }
	if r.seconds > 0 {
		app_announce(app, .Info, fmt.tprintf(i18n.tr("Capture in %d s"), r.seconds))
		app.countdown_shown = true
		return
	}
	// (the system's notification goes from the screen; a toast is in a window hidden during a capture)
	if app.countdown_shown && app.announcer.last != 0 { platform.notify_close(app.anchor, app.announcer.last) }
	app.countdown_shown = false
}

// The worker's results, in order.
@(private = "file")
app_results :: proc(app: ^App) {
	for r in worker_take(&app.worker) {
		switch v in r {
		case Result_Opened:
			app.backend = v.backend
			delete(app.default_folder)
			app.default_folder = v.default_folder
			if v.error != .None { log.errorf("no capture here: %s", FLOW_ERROR_TEXT[flow_error_of(v.error)]) }
		case Result_Node:
			workflow_node_result(app, v)
		case Result_Run_Input:
			workflow_run_input_result(app, v)
		case Result_Combined:
			history_combined(app, v)
		case Result_Workflows:
			workflows_loaded(app, v)
		case Result_Picture:
			workflow_preview_picture(app, v)
		case Result_Copy_Encoded:
			editor_copied(app, v)
		case Result_Thumbnail:
			workflow_thumbnail_result(app, v)
		case Result_History:
			history_result(app, v)
		case Result_Uploaders:
			app_uploaders(app, v)
		case Result_Integrated:
			if v.problem != "" { log.error(v.problem) }
			delete(v.problem)
		case Result_Setup_Facts:
			updates_installed(app, v)
		case Result_Countdown:
			app_countdown(app, v)
		case Result_Desktop:
			app_desktop(app, v)
		case Result_Shot:
			app_shot(app, v)
		case Result_Scroll_Frame:
			app_scroll_frame(app, v)
		case Result_Scroll_Done:
			app_scroll_done(app, v)
		case Result_Saved:
			editor_saved(app, v)
		case Result_Uploaded:
			editor_uploaded(app, v)
		case Result_Written:
			if !v.ok { log.errorf("%s cannot be written", v.path) }
			delete(v.path)
		}
	}
}

@(private = "file")
app_desktop :: proc(app: ^App, d: Result_Desktop) {
	d := d
	if _, capturing := app.flow.(Flow_Capturing); !capturing {
		desktop_free(&d)
		return
	}
	if d.error != .None {
		error := flow_error_of(d.error)   // (read before desktop_free, which clears d)
		desktop_free(&d)
		app_step(app, Flow_Capture_Failed{error})
		app_desktop_failed(app)
		return
	}
	app.desktop, app.has_desktop = d, true
	app_step(app, Flow_Captured{})
	mode := Overlay_Mode.Region
	if s, selecting := app.flow.(Flow_Selecting); selecting { mode = overlay_mode_of(s.source) }
	if !overlay_show(app, mode) {
		log.warnf("overlay cannot show (outputs=%d, frame=%dx%d)", len(app.desktop.outputs), app.desktop.frame.width, app.desktop.frame.height)
		app_desktop_drop(app)
		app_step(app, Flow_Capture_Failed{.Failed})
		app_desktop_failed(app)
	}
}

// The desktop for a rectangle could not be read or shown: the recording or the scrolling capture waiting for it ends
// too. A recording says it its own way; the others say why there is no picture.
@(private = "file")
app_desktop_failed :: proc(app: ^App) {
	// (drop any device woken during app_capture_start when no window opens)
	if app.shared.main != nil && render.resting(&app.shared.r) { render.release_preloaded_device() }
	switch app.capture_use {
	case .Record:
		app_record_abandoned(app, failed = true)
		app_step(app, Flow_Reset{})
		return
	case .Scroll:
		app_scroll_unchosen(app)
	case .Picture:
	}
	app_outcome(app)
}

app_desktop_drop :: proc(app: ^App) {
	if app.has_desktop { desktop_free(&app.desktop) }
	app.has_desktop = false
}

// What the overlay decided, after its frame.
app_region_confirmed :: proc(app: ^App, r: Rect) {
	// (what Source.Last_Region takes again, a recording's region too)
	app.last_region, app.has_last_region = r, true
	switch app.capture_use {
	case .Record:
		overlay_hide(app)
		app_record_chosen(app, r)
		return
	case .Scroll:
		// (the capture flow is done with the frozen desktop: the scrolling capture reads the live one)
		app_step(app, Flow_Cancelled{})
		overlay_hide(app)
		app_desktop_drop(app)
		app_scroll_chosen(app, r)
		return
	case .Picture:
	}
	if !app_step(app, Flow_Confirmed{}) { return }
	overlay_hide(app)
	// (the desktop stays until the cut comes back: the worker reads it)
	worker_send(&app.worker, Job_Crop{app.desktop.frame, r})
}

// The colour picker's click: the colour's words on the clipboard ("#rrggbb", or "rgb(r, g, b)" with `rgb`), and said.
app_color_picked :: proc(app: ^App, c: [4]u8, rgb: bool) {
	if !app_step(app, Flow_Picked{}) { return }
	overlay_hide(app)
	app_desktop_drop(app)
	text := color_pick_text(c, rgb)
	if !platform.clipboard_set(app.anchor, {text = text}) {
		app_announce(app, .Bad, i18n.tr("The colour cannot go to the clipboard"), text)
		return
	}
	app_announce(app, .Good, fmt.tprintf(i18n.tr("Colour %s copied"), text))
}

app_region_cancelled :: proc(app: ^App) {
	app_step(app, Flow_Cancelled{})
	overlay_hide(app)
	app_desktop_drop(app)
	switch app.capture_use {
	case .Record:  app_record_abandoned(app, failed = false)
	case .Scroll:  app_scroll_unchosen(app)
	case .Picture:
	}
}

@(private = "file")
app_shot :: proc(app: ^App, r: Result_Shot) {
	render.trace_mark("picture from the worker")
	r := r
	#partial switch s in app.flow {
	case Flow_Capturing:
		if r.error != .None {
			if app.shared.main != nil && render.resting(&app.shared.r) { render.release_preloaded_device() }
			app_step(app, Flow_Capture_Failed{r.error})
			app_outcome(app)
			return
		}
		app_step(app, Flow_Captured{})
		app_chain(app, r.shot)
	case Flow_Encoding:
		if s.source == .Region { app_desktop_drop(app) }
		if r.error != .None {
			shot_free(&r.shot)
			app_step(app, Flow_Save_Failed{r.error})
			app_outcome(app)
			return
		}
		app_chain(app, r.shot)
	case:
		shot_free(&r.shot)
	}
}

// The picture of a capture goes to a run of its trigger's workflow (workflow_app.odin), which owns it from now on: the
// capture is over (Flow_Handed), and another may start while the run goes on. A recording's region and a scrolling
// capture's page come from the overlay: no picture comes here.
@(private = "file")
app_chain :: proc(app: ^App, shot: Shot) {
	if app.capture_use != .Picture {
		shot := shot
		shot_free(&shot)
		return
	}
	if workflow_capture(app, app.capture_target, shot) {
		app_step(app, Flow_Handed{})
		return
	}
	app_step(app, Flow_Save_Failed{.No_Workflow})
	app_outcome(app)
}

// What cliche did (copied, saved, recorded), said as the person chose (general.messages): a notification of the
// system, else a toast of `window` (where it was asked: an editor; nil: the main window when it is shown). With no
// window to show a toast in, the console only.
app_announce :: proc(app: ^App, kind: ui.Toast_Kind, title: string, body := "", window: ^host.Host = nil) {
	// (this notification replaces the one before: a click on it opens nothing of the last run's, but its history)
	workflow_notice_forget(app)
	h := window
	if h == nil && app.history_window.visible { h = &app.history_window.host }
	if h == nil { h = app.shared.main }   // (hidden: a toast there waits for it; the system's notification is what is seen)
	if h == nil {
		// (no window at all yet, so no toast: the system's notification alone, and the console)
		log.infof("%s%s%s", title, body != "" ? ": " : "", body)
		if app.announcer.mode == .Off && kind != .Bad { return }
		if app.announcer.mode != .Window && !app.announcer.missing {
			platform.notify_async(app.anchor, {title = title, body = body, silent = true, replace = app.announcer.last})
		}
		return
	}
	// (the toasts of the window chosen, whichever interface is in use; not kept: that window may close)
	app.announcer.state = &h.state
	ui.announce(&app.announcer, kind, title, body)
	app.announcer.state = nil
	h.settle = max(h.settle, 3)
}

// A capture that failed: told to the user, then Idle. (A capture that worked is told by its workflow's run.)
@(private = "file")
app_outcome :: proc(app: ^App) {
	if s, failed := app.flow.(Flow_Failed); failed {
		title := i18n.tr("No screenshot")
		switch {
		case s.source == .Color: title = i18n.tr("No colour")
		case s.source == .Ruler: title = i18n.tr("No ruler")
		case app.capture_target.workflow != 0:
		case app.capture_target.trigger == .Qr:  title = i18n.tr("No QR code")
		case app.capture_target.trigger == .Ocr: title = i18n.tr("No text")
		}
		body := FLOW_ERROR_TEXT[s.error]
		log.warn(body)
		app_announce(app, .Bad, title, i18n.tr(body))
	}
	app_step(app, Flow_Reset{})
}

// The anchor's events: the shortcuts' presses (Windows: a hotkey is a window's event).
@(private = "file")
app_anchor_events :: proc(app: ^App) {
	for e in platform.poll_events(app.anchor, false) {
		// (Escape, taken from the desktop while a scrolling capture runs: not one of the shortcuts' ids)
		if e.kind == .Hotkey && e.hotkey == SCROLL_ESCAPE_HOTKEY {
			app_scroll_cancel(app)
			continue
		}
		if shortcuts.feed(app.shortcuts, e) { continue }
		// (a clipboard read for a run, an Ask node's answer, a click on the last run's notification)
		if workflow_anchor_event(app, e) { continue }
		if e.kind == .Notification_Click {
			// (the notification's activation token lets the history's window come to the front on Wayland)
			delete(app.token)
			app.token = strings.clone(platform.notify_activation_token(app.anchor))
			history_window_show(app, app.notice_entry)
		}
	}
}

@(private = "file")
app_tray_open :: proc(app: ^App) {
	app.tray = platform.tray_create(app.anchor, nil, APP_TITLE)
	if app.tray == nil { return }   // (no notification area: the commands still work)
	app_tray_icon(app, recording = false)
	app_tray_menu(app)
}

// The tray's icon: the corners of a selection, with a red dot while the recorder runs.
app_tray_icon :: proc(app: ^App, recording: bool) {
	if app.tray == nil { return }
	icon := recording ? tray_icon_recording_rgba(TRAY_ICON_SIZE, context.temp_allocator) : tray_icon_rgba(TRAY_ICON_SIZE, context.temp_allocator)
	platform.tray_set_icon_rgba(app.tray, icon, {TRAY_ICON_SIZE, TRAY_ICON_SIZE})
}

// The menus of the tray: at rest, while a recording is ready, while it runs.
Tray_Menu :: enum u8 { Rest, Ready, Recording }

@(private = "file")
TRAY_SHORTCUT_TEXT := [Shortcut_Action]string{
	.Screen = i18n.later("Capture the screen"), .Region = i18n.later("Capture a region"), .Record = i18n.later("Record a video"), .Record_Gif = i18n.later("Record a GIF"),
	.Window = i18n.later("Capture the window in front"), .Ocr = i18n.later("Read the text"), .Qr = i18n.later("Read a QR code"),
	.All_Screens = i18n.later("Capture all the screens"), .Last_Region = i18n.later("Capture the last region again"), .Color = i18n.later("Pick a colour"),
	.Ruler = i18n.later("Measure on the screen"),
}

// The tray's menu for the recording's state, each command with the keys that run it (tray_keys).
app_tray_menu :: proc(app: ^App) {
	app.tray_language = i18n.version()
	app.tray_auto = tray_auto_now(app)
	app.tray_scroll = scroll_busy(&app.scroll)
	if app.tray == nil { return }
	switch {
	case record_running(app.record): app.tray_menu = .Recording
	case record_ready(app.record):   app.tray_menu = .Ready
	case:                            app.tray_menu = .Rest
	}
	items := make([dynamic]platform.Tray_Menu_Item, 0, 16, context.temp_allocator)
	switch app.tray_menu {
	case .Ready:
		keys := app.tray_keys[record_format(app.record) == .Gif ? .Record_Gif : .Record]
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Record_Start), text = i18n.tr("Start recording"), default = true, shortcut = keys})
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Record_Cancel), text = i18n.tr("Cancel")})
	case .Recording:
		keys := app.tray_keys[record_format(app.record) == .Gif ? .Record_Gif : .Record]
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Record_Stop), text = i18n.tr("Stop recording"), default = true, shortcut = keys})
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Record_Cancel), text = i18n.tr("Cancel recording")})
	case .Rest:
		default_item := tray_item_of_click(app.settings.tray_click)
		for a in Shortcut_Action {
			item := Tray_Item(int(Tray_Item.Screen) + int(a))
			append(&items, platform.Tray_Menu_Item{id = int(item), text = i18n.tr(TRAY_SHORTCUT_TEXT[a]), default = item == default_item, shortcut = app.tray_keys[a]})
		}
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Edit), text = i18n.tr("Capture a region and edit"), shortcut = app.tray_edit_keys})
		// (a check item: its mark says whether it runs; its words, the interval it takes)
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Auto_Capture), kind = .Check, checked = app.tray_auto.running, text = fmt.tprintf(i18n.tr("Auto capture every %d s"), app.tray_auto.seconds)})
		// (checked while one runs: a click then cancels it)
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Scrolling_Capture), kind = .Check, checked = app.tray_scroll, text = i18n.tr("Scrolling capture")})
		append(&items, platform.Tray_Menu_Item{kind = .Separator})
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Upload_Clipboard), text = i18n.tr("Upload the clipboard")})
		append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Upload_File), text = i18n.tr("Upload files…")})
	}
	append(&items, platform.Tray_Menu_Item{kind = .Separator})
	if recent := tray_recent_items(app); len(recent) > 0 {
		append(&items, platform.Tray_Menu_Item{text = i18n.tr("Recent"), children = recent})
	}
	append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.History), text = i18n.tr("History"), default = app.tray_menu == .Rest && app.settings.tray_click == .History})
	append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Workflows), text = i18n.tr("Workflows")})
	append(&items, platform.Tray_Menu_Item{kind = .Separator})
	append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Settings), text = i18n.tr("Settings"), default = app.tray_menu == .Rest && app.settings.tray_click == .Settings})
	append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.About), text = i18n.tr("About Cliche")})
	append(&items, platform.Tray_Menu_Item{id = int(Tray_Item.Quit), text = i18n.tr("Quit Cliche")})
	platform.tray_set_menu(app.tray, items[:])
}

// The tray item a click on the icon runs (general.tray_click): the menu marks it as the default.
@(private = "file")
tray_item_of_click :: proc(c: Tray_Click) -> Tray_Item {
	switch c {
	case .Region:   return .Region
	case .Screen:   return .Screen
	case .Window:   return .Window
	case .Qr:       return .Qr
	case .Ocr:      return .Ocr
	case .Record:   return .Record
	case .History:  return .History
	case .Settings: return .Settings
	}
	return .None
}

// Once a turn of the loop: the menu built again when the keys that work changed (the settings, or the system's answer:
// the shortcuts' service wakes the loop when it comes), or the recording's state or the language did. A few strings
// compared, not a frame's work.
@(private = "file")
app_tray_follow :: proc(app: ^App) {
	if app.tray == nil { return }
	changed := false
	for a in Shortcut_Action {
		keys := shortcut_keys(app, a)
		if keys == app.tray_keys[a] { continue }
		delete(app.tray_keys[a])
		app.tray_keys[a] = strings.clone(keys)
		changed = true
	}
	// ("Capture a region and edit" has no fixed keys: its workflow's own, when that workflow has some)
	edit_keys := ""
	if wf := workflows_for(&app.workflows, .Edit); wf != nil { edit_keys = workflow_shortcut_keys(app, wf.id) }
	if edit_keys != app.tray_edit_keys {
		delete(app.tray_edit_keys)
		app.tray_edit_keys = strings.clone(edit_keys)
		changed = true
	}
	menu := Tray_Menu.Rest
	if record_running(app.record) { menu = .Recording } else if record_ready(app.record) { menu = .Ready }
	if changed || menu != app.tray_menu || app.tray_language != i18n.version() || tray_recent_due(app) || tray_auto_now(app) != app.tray_auto || scroll_busy(&app.scroll) != app.tray_scroll { app_tray_menu(app) }
}

// The auto capture's item as it must show now.
@(private = "file")
tray_auto_now :: proc(app: ^App) -> Tray_Auto {
	return {running = auto_capture_running(&app.auto_capture), seconds = app.settings.auto_interval_s}
}

@(private = "file")
app_tray :: proc(app: ^App) {
	if app.tray == nil { return }
	for e in platform.tray_poll(app.tray) {
		#partial switch e.kind {
		case .Click:
			// (while a recording is ready a click starts it; while it runs a click stops it)
			if record_ready(app.record) { app_record_start(app); continue }
			if record_running(app.record) { app_record_stop(app); continue }
			switch app.settings.tray_click {
			case .Region:   app_trigger(app, .Region)
			case .Screen:   app_trigger(app, .Screen)
			case .Window:   app_trigger(app, .Window)
			case .Qr:       app_trigger(app, .Qr)
			case .Ocr:      app_trigger(app, .Ocr)
			case .Record:   app_record_trigger(app, .Mp4)
			case .History:  history_window_show(app)
			case .Settings: settings_show(app)
			}
		case .Menu_Item:
			if e.item >= TRAY_RECENT_ID {
				tray_recent_chosen(app, e.item - TRAY_RECENT_ID)
				continue
			}
			switch Tray_Item(e.item) {
			case .Screen, .Region, .Record, .Record_Gif, .Window, .Ocr, .Qr, .All_Screens, .Last_Region, .Color, .Ruler:
				app_shortcut_run(app, Shortcut_Action(e.item - int(Tray_Item.Screen)))
			case .Edit:          app_trigger(app, .Edit)
			case .Auto_Capture:  app_auto_capture_toggle(app)
			case .Scrolling_Capture: app_scroll_toggle(app)
			case .Upload_Clipboard: workflow_from_clipboard(app)
			case .Upload_File:   workflow_from_files(app)
			case .Workflows:     workflows_show(app)
			case .Record_Start:  app_record_start(app)
			case .Record_Stop:   app_record_stop(app)
			case .Record_Cancel: app_record_cancel(app)
			case .History:       history_window_show(app)
			case .Settings:      settings_show(app)
			case .About:         about_show(app)
			case .Quit:          app.quit = true
			case .None:
			}
		}
	}
}

// A preference was set or reset: the settings read again and applied (the file is written at the end of the turn,
// app_prefs_save).
app_prefs_changed :: proc(app: ^App) {
	crash_settings_keep(&app.crash_settings, &app.prefs)
	settings_free(&app.settings)
	app.settings = prefs_read(&app.prefs)
	app.announcer.mode = prefs_page.announce_mode(&app.prefs)
	app_shortcuts_follow_prefs(app)
	app_auto_capture_follow_prefs(app)
	app_integrate(app, force = false)
	app_title_follow(app)
	history_prefs_changed(app)
}

// Once a turn of the loop: the preferences changed since the last text go to the writer's thread.
@(private = "file")
app_prefs_save :: proc(app: ^App) {
	config.user_writer_save(&app.prefs_writer, &app.prefs)
	if config.user_writer_failed(&app.prefs_writer) { app_announce(app, .Bad, i18n.tr("The preferences cannot be written"), prefs_file()) }
}

// The system's dialog for a folder, its answer at a next frame of the main window (where it was asked): the save folder
// (node 0), or a Save node's.
app_pick_folder :: proc(app: ^App, start: string, workflow: u64 = 0, node: u64 = 0) {
	Pick :: struct { app: ^App, workflow, node: u64 }
	ui.file_dialog(&app.history_window.host.state, .Folder, {title = i18n.tr("The folder of the screenshots"), start_dir = start}, proc(r: platform.Dialog_Result, user: rawptr) {
		pick := (^Pick)(user)
		defer free(pick)
		app := pick.app
		path := r.status == .Chosen && len(r.paths) > 0 ? r.paths[0] : ""
		if pick.node != 0 {
			workflow_folder_chosen(app, pick.workflow, pick.node, path)
		} else if path != "" && config.set_from_string(&app.prefs, "save.folder", path, .User) == .None {
			app_prefs_changed(app)
		}
	}, new_clone(Pick{app, workflow, node}))
}

// The system's dialog for a ShareX uploader; the file chosen is copied in on the worker.
app_import_uploader :: proc(app: ^App) {
	patterns := []string{"*.sxcu"}
	filters := []platform.File_Filter{{i18n.tr("ShareX uploaders"), patterns}}
	ui.file_dialog(&app.history_window.host.state, .Open, {title = i18n.tr("A ShareX uploader"), filters = filters}, proc(r: platform.Dialog_Result, user: rawptr) {
		app := (^App)(user)
		if r.status != .Chosen || len(r.paths) == 0 { return }
		worker_send(&app.worker, Job_Import_Uploader{path = strings.clone(r.paths[0])})
	}, app)
}

// cliche's launcher and its start with the session as the preferences say: at the start (the files may have gone),
// then when one of the two changes.
app_integrate :: proc(app: ^App, force: bool) {
	want := [2]bool{app.settings.menu, app.settings.autostart}
	if !force && want == app.integrated { return }
	app.integrated = want
	worker_send(&app.worker, Job_Integrate{menu = want[0], autostart = want[1]})
}

// The uploaders found (the settings' list); one just imported becomes the one used, when it is a host (a shortener or a
// sharing service is chosen on its workflow node).
@(private = "file")
app_uploaders :: proc(app: ^App, r: Result_Uploaders) {
	uploaders_result_free(&app.uploaders)
	app.uploaders = r
	if r.imported != "" && slice.contains(r.names, r.imported) && config.set_from_string(&app.prefs, "upload.uploader", r.imported, .User) == .None { app_prefs_changed(app) }
	if r.import_problem != "" { log.warn(r.import_problem) }
}
