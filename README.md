# Floppy

A Windows and macOS file manager and an embeddable file browser written in Nim with
[Silky](https://github.com/treeform/silky) and
[Windy](https://github.com/treeform/windy).

## Build on Windows

Use Nim 2.2.4 or newer, Nimby, and MinGW-w64 with `gcc` and `windres`
on your PATH. From a fresh directory containing the Floppy checkout,
run the following in PowerShell.

```powershell
nimby sync floppy/dependencies.lock
Set-Location floppy
nim r -d:release tools/build_app.nim
.\bin\floppy.exe .
```

The GUI executable includes the icon and Rubik fonts. It opens your home
folder by default. Pass a directory to start elsewhere, for example
`.\bin\floppy.exe C:\Windows --icons`. The location field also accepts
drive roots, UNC shares, relative paths and `~`. Right-click empty space
in the file pane to create items or open PowerShell in that folder.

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

Both executables also accept `--hidden` to show hidden items and
`--screenshot=window.png` to save a window preview to an unused filename.

## Working with files

Double-click a folder to navigate or a file to launch its default app.
Ctrl-click on Windows or Command-click on macOS toggles individual items.
Shift-click selects a range. Use the arrow keys to move the selection.
The list headings sort by name, kind, date, or size. Click the magnifying
glass to replace the toolbar actions with a search field. Type to filter
names in the current folder. Escape or the × button clears the filter and
restores the actions.

| Action | Windows | macOS |
| --- | --- | --- |
| Back or forward | Alt+← or Alt+→ | ⌘[ or ⌘] |
| Enclosing folder or home | Alt+↑ or Alt+Home | ⌘↑ or ⇧⌘H |
| Edit path | Ctrl+L or Alt+D | ⇧⌘G or ⌘L |
| Filter this folder | Ctrl+F | ⌘F |
| Icons or list | Ctrl+1 or Ctrl+2 | ⌘1 or ⌘2 |
| Refresh or show hidden items | F5 or Ctrl+H | ⌘R or ⇧⌘. |
| Open | Enter | ⌘O |
| Properties (Windows) or Quick Look (Mac) | Alt+Enter or Space | Space |
| Rename | F2 | Return |
| New folder or empty file | Ctrl+Shift+N or Ctrl+N | ⇧⌘N or ⌘N |
| Copy files or paths | Ctrl+C or Ctrl+Shift+C | ⌘C or ⌥⌘C |
| Cut files | Ctrl+X | Use Copy and Move Here |
| Paste or Move Here | Ctrl+V or Ctrl+Shift+V | ⌘V or ⌥⌘V |
| Select all or duplicate | Ctrl+A or Ctrl+D | ⌘A or ⌘D |
| Show in Explorer or Finder | Ctrl+Shift+R | ⇧⌘R |
| Recycle or trash with confirmation | Delete | ⌘Delete |

Copy and paste uses native file selections and works with Explorer and
Finder. On Windows, pasting a cut selection moves it. Dragging files
into Floppy copies them to the displayed folder. Dragging out offers a copy
to the receiving app. Copying within the same folder creates a uniquely
named duplicate. Other collisions stop the operation without overwriting
the destination. A batch can partially complete if the filesystem reports
an error mid-transfer. Floppy cancels removal if an item cannot go to
the Recycle Bin or Trash.

On Windows, folder moves stay on one volume. Copies stop at reparse
points, including symbolic links and junctions, to avoid following them
into other folders. Hidden items include both dotfiles and files with the
Windows hidden attribute.

## Embed

Importing `floppy` exposes the browser view, directory types, folder tree,
file icons and transfer progress. It does not start a window or link the
standalone file manager's native shell modules. The host supplies the listings
and decides how to handle navigation, downloads, dragging and terminals.

* Register `addBrowserAssets` when building your Silky atlas. The embedded
  view also uses the host's Small, Heading and MarkdownH1 fonts, standard
  controls, sidebar and popup patches, and status animation.
* Hold a `FileBrowserView` and call `sk.showDirectory(view, listing)`.
  Use `treeOnly = true` for a lazy branch expansion.
* Call `sk.drawFileBrowser` inside a Silky UI frame and handle the returned
  `FileBrowserInteraction`. Use `backLabel` for the host's return control.
  The desktop app uses the same `drawTree` and `drawEntries` with a local
  toolbar, selection state and native menus.
* Call `sk.closeFileBrowser(window, view)` on dismissal. The current widget
  uses one set of field and scroll identifiers per Silky context.

## Checks

Run the following from the project root. The file tests use temporary
fixtures. On Windows the file tests need permission to create symbolic
links. The Silky tests drive the UI without a visible window.

```sh
nim r tests/test_localfiles.nim
nim r tests/test_fileops.nim
nim r tests/test_localjobs.nim
nim r -d:silkyTesting tests/test_desktopviews.nim
```

## License

MIT. The Rubik fonts are licensed under the SIL Open Font License in
[data/OFL-Rubik.txt](data/OFL-Rubik.txt).
