# Floppy

A macOS file manager and an embeddable file browser written in Nim with
[Silky](https://github.com/treeform/silky) and
[Windy](https://github.com/treeform/windy).

## Build on a Mac

With Nim 2.2.4 or newer, Nimby, and the Xcode command line tools installed,
run these commands from the directory containing the Floppy checkout.

```sh
nimby sync floppy/dependencies.lock
cd floppy
nim r -d:release tools/build_app.nim
open bin/Floppy.app --args "$PWD"
```

The ad hoc signed bundle includes the fonts and icon. Drag it to the Dock
or copy it to Applications. When launched from the Dock it starts in your
home folder. To start elsewhere, pass one folder path to the executable.

```sh
bin/Floppy.app/Contents/MacOS/floppy ~/Downloads --icons
```

The executable also accepts `--hidden` to show hidden items and
`--screenshot=window.png` to save a window preview to an unused filename.

## Working with files

Double-click a folder to navigate or a file to launch its default app.
Command-click to toggle individual items, Shift-click for a range, or use
the arrow keys. The list headings sort by name, kind, date, or size.
The filter matches names in the current folder. Escape clears it.

| Action | Shortcut |
| --- | --- |
| Back or forward | ⌘[ or ⌘] |
| Enclosing folder or home | ⌘↑ or ⇧⌘H |
| Edit path | ⇧⌘G or ⌘L |
| Filter this folder | ⌘F |
| Icons or list | ⌘1 or ⌘2 |
| Refresh or show hidden items | ⌘R or ⇧⌘. |
| Open or Quick Look | ⌘O or Space |
| Rename | Return |
| New folder or empty file | ⇧⌘N or ⌘N |
| Copy files or paths | ⌘C or ⌥⌘C |
| Paste copies or move here | ⌘V or ⌥⌘V |
| Select all or duplicate | ⌘A or ⌘D |
| Show in Finder | ⇧⌘R |
| Move to Trash with confirmation | ⌘Delete |

Copy and paste uses macOS file URLs and works with Finder. Dragging files
into Floppy copies them to the displayed folder. Dragging out offers a copy
to the receiving app. Copying within the same folder creates a uniquely
named duplicate. Other collisions stop the operation without overwriting
the destination. A batch can partially complete if the filesystem reports
an error mid-transfer. Trash never falls back to permanent deletion.

## Embed

Importing `floppy` exposes the browser view, directory types, folder tree,
file icons and transfer progress. It does not start a window or link the
standalone file manager's AppKit modules. The host supplies the listings
and decides how to handle navigation, downloads, dragging and terminals.

* Register `addBrowserAssets` when building your Silky atlas. The embedded
  view also uses the host's Small, Heading and MarkdownH1 fonts, standard
  controls, sidebar and popup patches, and status animation.
* Hold a `FileBrowserView` and call `sk.showDirectory(view, listing)`.
  Use `treeOnly = true` for a lazy branch expansion.
* Call `sk.drawFileBrowser` inside a Silky UI frame and handle the returned
  `FileBrowserInteraction`. Use `backLabel` for the host's return control.
  The desktop app uses the same `drawTree` and `drawEntries` with a local
  toolbar, selection state and AppKit menus.
* Call `sk.closeFileBrowser(window, view)` on dismissal. The current widget
  uses one set of field and scroll identifiers per Silky context.

## Checks

Run the following from the project root. The file tests use temporary
fixtures. The Silky tests drive the UI without a visible window.

```sh
nim r tests/test_localfiles.nim
nim r tests/test_fileops.nim
nim r tests/test_localjobs.nim
nim r -d:silkyTesting tests/test_desktopviews.nim
```

## License

MIT. The Rubik fonts are licensed under the SIL Open Font License in
[data/OFL-Rubik.txt](data/OFL-Rubik.txt).
