# cliche

A screenshot and screen-recording tool for Linux (Wayland first), Windows and macOS, in Formula, on the `ext/trame` submodule
(Trame, collection `trame`). In the spirit of ShareX: capture, then a workflow the user edits as a graph (transforms, branches,
conditions, the editor as a step, clipboard, file, upload, QR, OCR).

Read first: [README.md](README.md), [src/md/README.md](src/md/README.md), [docs/architecture.md](docs/architecture.md),
[docs/configuration.md](docs/configuration.md).

## Build and test

Keep Trame read-only. Use `TRAME` to select its root. The default is `ext/trame`.
Use the application’s `build/` directory for generated files and the Windows runtime.

Every step is a command of `tools/clichetool` (`help` lists them). Build `tools/clichetool` once:

    mkdir -p build
    formula build --emit obj --collection trame=ext/trame/src --collection vendor=ext/trame/vendor tools/clichetool -o build/clichetool.o
    cc -no-pie build/clichetool.o -lm -ldl -lpthread -o build/clichetool && rm -f build/clichetool.o
    ./build/clichetool <command>

- `build [release]` builds `build/cliche` (`build.sh` / `build.bat` are shortcuts). Without `release`: no optimisation,
  the fastest build, for iterating.
- `check`: `formula check` for all three systems, the changelog fragments, the tests and a release build.
- `changelog new <type> <text>` writes a fragment.
- Linux: `nix develop` first (`flake.nix`). `nix build` builds the package.
- macOS: see [docs/development.md](docs/development.md) for the native linker and package checks.

## Rules

- What another program could use goes in trame, generic, with its docs, tests and changelog fragment (the capture
  is `trame:capture`, the GIF encoder `trame:gif`); cliche then points to the toolkit's new tag.
- Nothing slow on the interface's thread: capture, encoding, disk and network run on the worker (`src/worker.fm`), and
  their results are posted back.
- The capture flow is one state machine (`src/flow.fm`): one union, one transition procedure, tested without a window.
- A workflow's run is one state machine too (`src/workflow_run.fm`), pure and tested without a window; picture work
  runs on the worker (`src/workflow_ops.fm`), the clipboard, notifications and the editor on the interface's thread
  (`src/workflow_app.fm`). The node catalog (`src/workflow_nodes.fm`) describes each kind's ports and parameters:
  the inspector and the node's summary need no code per kind.
- Platform code goes in files with a system suffix (`*_linux.fm`, `*_windows.fm`, `*_darwin.fm`, `*_other.fm`).
- A preference is a `config.Def` in `src/settings.fm` with its line in `docs/configuration.md` (a test checks it), and
  its control on a page of the settings.
- Tests never touch the person's desktop or clipboard. The macOS package tests open windows only on a disposable CI runner.
- Automation is a command of `tools/clichetool`, never a shell, batch, PowerShell, Python or Node script.
- Comments and commit messages are in English. Comments say why.
- Commits: author and committer `sachahjkl <sacha@sacha.house>`, no attribution trailer, no session link.

## Changelog

- `CHANGELOG.md` follows Keep a Changelog and semantic versioning. It is never edited by hand.
- A change a person sees is one fragment in `changelog.d/` (its README says the format), written by
  `clichetool changelog new <type> <text>`, in the same commit as the change.
- `clichetool ship` assembles the fragments into the version's section; `clichetool check` checks the fragments and
  the file.

## Roadmap

- `ROADMAP.md`, beside `CHANGELOG.md`, holds cliche's planned work: `# Roadmap`, then `## Now`, `## Next` and `## Later`,
  each a list. Each entry starts with a bold summary, then one or two sentences on what it gives the user. No dates, no
  front matter.
- When a work is done, remove its entry in the same commit as its changelog fragment.
- Work that touches several programs goes in the roadmap of trame.
- `clichetool check` checks its format with the changelog's.

## Intent

This project follows <https://srcmd.org>, with the Markdown in `src/md`. Read `src/md/README.md` first.

- Change the intent first, then derive the code and the tests. A change of design changes its intent file in the same
  commit.
- Keep there what the code does not show: the purpose, the decisions, the refused alternatives, the subtle points.
- `src/md/README.md` lists every other file of the folder in its `## File Index`.

## Key prompts

Apply these to every task, before you write code:

- "Exercise abstract thinking when considering this task."
- "Reduce this problem to its irreducible constraints and rebuild it from zero."
- "What would a principal architect immediately rewrite before even starting this?"
- "Design the single test that breaks this design on day one."
- "What higher-level abstraction would make this entire problem disappear?"
- "Find all of the implicit state machines in my app."
