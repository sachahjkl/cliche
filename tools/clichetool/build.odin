package clichetool

// build, test, check: the toolkit's (toolbox.build_commands), over cliche's options; shots: the windows offscreen.

import "core:fmt"
import "core:os"
import tk_changelog "gt:changelog"
import cli "gt:cli"
import toolbox "gt:toolbox"

// The French catalogue has every text of the code, translated: `clichetool i18n fr` writes it, check compares it.
I18N := toolbox.I18n_Catalogues{dirs = {"src"}, folder = "i18n"}

// (notices: the notices name every crate the executable links: a new crate in the toolkit's native libraries changes them)
build_options :: proc() -> toolbox.Build_Options {
	p := project()
	return {project = p, changelog_command = tk_changelog.command(p), catalogues = I18N, notices = true, prepare = prepare_windows_warp}
}

// On Windows, places WARP 1.0.22 (Shader Model 6.9, fetched by build_native -> tk fetch_d3d12) beside the test and shots
// executables in build/; DIST_FILES never ships it.
@(private = "file")
prepare_windows_warp :: proc(p: toolbox.Project) -> bool {
	when ODIN_OS != .Windows {
		_ = p
		return true
	} else {
		src := fmt.tprintf("%s/build/d3d10warp.dll", toolbox.toolkit_dir(p))
		if !os.exists(src) { return true }
		_ = os.make_directory_all(toolbox.BUILD_DIR)
		dst := fmt.tprintf("%s/d3d10warp.dll", toolbox.BUILD_DIR)
		if err := os.copy_file(dst, src); err != nil && !os.exists(dst) {
			fmt.eprintfln("prepare: %s cannot be copied to %s: %v", src, dst, err)
			return false
		}
		return true
	}
}

// `prepare`: builds the native library and Windows runtime assets so CI can cache them before tests.
run_prepare :: proc(args: []string) -> cli.Exit {
	if len(args) > 0 { fmt.eprintln("clichetool prepare"); return .Usage }
	p := project()
	if !toolbox.build_native(p, release = true) { return .Failed }
	if !prepare_windows_warp(p) { return .Failed }
	return .Done
}

// The settings' pages, the editor, the history and the workflows, drawn offscreen by a build of the program with
// CLICHE_SHOTS (src/shots.odin): no window opens.
run_shots :: proc(args: []string) -> cli.Exit {
	p := project()
	folder := len(args) > 0 ? args[0] : "build/shots"
	// (the windows named after the folder, else the defaults: "motion", frame by frame, only when named)
	windows := len(args) > 1 ? args[1:] : []string{"settings", "editor", "history", "workflows", "record"}
	if !toolbox.build_native(p) { return .Failed }
	_ = os.make_directory_all(folder)
	out := fmt.tprintf("build/cliche-shots%s", ODIN_OS == .Windows ? ".exe" : "")
	if !toolbox.run(toolbox.odin_command(p, "build", "", {fmt.tprintf("-out:%s", out), "-debug", "-o:none", fmt.tprintf("-define:CLICHE_SHOTS=%s", folder)}), {echo = true}) { return .Failed }
	// (one window a run: a headless renderer has only its first one)
	for window in windows {
		if !toolbox.run({out, window}, {echo = true}) { return .Failed }
	}
	return .Done
}
