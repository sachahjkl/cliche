# The editor's two bars

The editor has a bar above the picture and a bar under it, both under the window's title bar (`title-bar.md`). Each is the toolkit's tool bar in its Wrap mode
(`ui.toolbar(id, {overflow = .Wrap})`; the toolkit's `src/md/features/toolbar.md`). Code: `editor_tools_bar` and
`editor_actions_bar` in `src/editor.fm`.

## Purpose

- **Above: what draws.** The tools, the Insert and Picture menus, then the properties of the tool or of the selection
  (colours, fill, width, heads, dashes, corners, text, steps, magnifier, blur, pixels, shadow).
- **Under: what is done with the picture.** The zoom, undo and redo, copy, save, upload, pin, then Cancel and Done at
  the right end.

The split follows what the hand does. A person draws with the bar above, many times per picture. They end with the bar
under, once per picture. ShareX's editor has the same split.

## Decisions

- **Save stays a single click.** The arrow offers Save as without changing the next Save or opening a dialog on Ctrl+S.
  Keep both halves in one wrapping control. While a file dialog is open, only Save as is unavailable.
  Use the palette's commands and labels. The shorter “Save” names a settings category in the translation catalogue.

- **An accepted save belongs to the application.** An editor or pin can close while encoding continues.
  History offers cancellation for the oldest pending save. The worker and Cancel compete for the same
  transition before writing. If Cancel wins, even Save as leaves an existing file untouched.
  If writing wins, do not report cancellation. Keep one result per attempt and announce it only once.

- **Nothing is hidden.** A window too narrow for a bar wraps it onto more lines (the Wrap mode). The canvas takes what
  is left. A tool that the person cannot see is a tool that they do not have.
- **Refused: a bar that folds into a "…" panel** (`ui.toolbar`'s old fold, cliche 0.3.0 to 0.5.0). The person had to
  open the panel to find a tool, and the tools that it hid changed with the width of the window. The person refused
  it. The toolkit's Fold mode is not used here for the same reason.
- **Refused: bars built by hand** (`ui.flow` in a row, cliche's own separators and end buttons). The toolkit's tool bar
  does the same in both of its modes, and other programs use it: one bar, one look.
- **Wrap related commands together.** Keep the tool order for the keyboard and the command palette.
  Group selection and drawing, text and highlighting, redaction, magnification and numbering, then picture operations.
  Crop, Cut out, Insert and Picture share a group. A single group of 18 buttons left Picture alone at 560 pixels.
  Let Trame measure each group at the current font size instead of choosing window breakpoints.
  The colour, fill and style controls follow these groups.
  Under: group Undo, Redo and Copy after Zoom. Start a new group at Save so its wider button can wrap
  with Upload and Pin without leaving Zoom alone. Cancel and Done stay pinned.
- **A property stays in one piece.** Each property is one `toolbar_control`: the colours and their "another colour"
  disc, or a label and its slider, go to the next line together, never split. A group goes to the next line whole; a
  group wider than a line wraps its properties, each whole. Bold is a tool (`on` while the text is bold).
- **Cancel and Done never wrap away from each other.** They are the pinned group at the end of the bar under. In a
  narrow window the actions wrap before them. Each is the tool of its command (Close, Done) with its own short words:
  the palette's Shift+Enter on Close or Done comes to it, and its tip is the command's.
- **The bar under has no separate zoom bar.** The zoom is the first item of the bar under, as in ShareX.
- **Both bars are centred** (`align = .Center`; the toolkit's default is the start). The picture is centred in the
  editor, and the bars that frame it are centred with it; each wrapped line is centred too.

## Subtle points

- The bars and shortcuts apply edits during the frame. Commands that start I/O or submit work wait until the frame
  ends, so they cannot block the build. They use the same dispatch path regardless of input.

- The picture scale and the window scale are independent. Changing screens must give the same button
  bounds as opening directly on the destination. Check this with the editor's fonts and icons: a change
  in the gap between icon and label can change the order of anonymous boxes.

- The colour popover anchors on the disc that opened it (`ed.color_anchor`, the disc's rect, built in its control).
  When the bar wraps, the disc moves, and the popover follows on the next frame.
- The Insert, Picture and zoom buttons are tools with a `menu`: each opens its menu under itself and is lit while it is
  open. The zoom tool's words are the zoom in percent.
- The Insert, Picture and zoom menus are built outside the bars (`editor_menus`, `editor_zoom_menu`). A menu that
  opened from a button stays open while the bar wraps under it.
- The spacing between the tools, the controls and the groups is the toolkit's, as in every bar. cliche adds none
  inside the bars; the colours' own gaps between their swatches are the control's.
