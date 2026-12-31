import std/[sets, tables]
import bumpy, pixie, silky, vmath
import silky/[semantics, testwindow]
import ../src/floppy/[desktopassets, desktopviews, directoryfiles, filebrowserviews,
  localfiles, commands, selections]

when defined(windows):
  import ../src/floppy/winmenus

  proc testShortcuts() =
    let w = testwindow.Window()
    proc check(keys: openArray[Button], command: LocalCommand, editing = false) =
      for key in keys: w.pressButton(key)
      doAssert shortcutCommand(w, editing) == command, $keys
      for key in keys: w.releaseButton(key)
      w.resetInputState()
    check([KeyEnter], OpenSelection)
    check([KeyF2], RenameSelection)
    check([KeyF5], RefreshFolder)
    check([KeyDelete], TrashSelection)
    check([KeyRightControl, KeyX], CutSelection)
    check([KeyLeftControl, KeyC], CopySelection)
    check([KeyLeftControl, KeyV], PasteHere)
    check([KeyLeftControl, KeyLeftShift, KeyN], NewFolder)
    check([KeyLeftAlt, KeyUp], GoUp)
    check([KeyLeftAlt, KeyLeft], GoBack)
    check([KeyLeftAlt, KeyRight], GoForward)
    check([KeyLeftControl, KeyF], FindFiles, true)
    check([KeyLeftControl, KeyL], GoToFolder, true)
    check([KeyDelete], NoCommand, true)
    check([KeyEnter], NoCommand, true)
    check([KeyLeftControl, KeyV], NoCommand, true)
    check([KeyLeftControl, KeyRightAlt, KeyX], NoCommand)
    doAssert folderTitle("C:\\") == "C:\\"

  testShortcuts()

const project = DirectoryListing(path: "/project", parent: "/", entries: @[
  DirectoryEntry(name: "src", path: "/project/src", directory: true),
  DirectoryEntry(name: "a.txt", path: "/project/a.txt", size: 8),
  DirectoryEntry(name: "b.txt", path: "/project/b.txt", size: 2)
])

proc testDesktop(atlas: SilkyAtlas, width: int) =
  var
    h = newTestHarness(atlas, width, 680)
    view: DesktopView
  let
    sk = h.sk
    w = h.window
  proc draw() =
    h.beginFrame()
    sk.drawDesktop(w, view, w.size.vec2)
    h.endFrame()
    w.resetInputState()

  proc click(label: string, double = false, button = MouseLeft) =
    let node = h.findByText(label, "Button")
    doAssert node != nil, label & "\n" & h.snapshot()
    let area = node.rect
    doAssert area.w > 0 and area.h > 0 and area.x + area.w <= width.float32
    w.moveMouse((area.x + area.w/2).int, (area.y + area.h/2).int)
    draw()
    w.pressButton(button)
    if double: w.pressButton(DoubleClick)
    draw()
    w.releaseButton(button)
    if double: w.releaseButton(DoubleClick)
    draw()

  sk.setListing(view, project)
  draw()
  doAssert h.findByText("Back to chats") == nil and h.findByText("Download") == nil
  doAssert h.findByText("Floppy") == nil
  doAssert h.findByText("3 items") == nil
  doAssert sk.semantic.root.findByName("current folder") == nil
  doAssert sk.semantic.root.findByName("status divider") == nil
  doAssert sk.semantic.root.findByName("folder status") == nil
  let
    find = h.findByText("Find in folder", "Button")
    path = h.findByText("Go to folder")
    grid = h.findByText("Icon view", "Button")
  doAssert find != nil and path != nil and grid != nil
  doAssert find.rect.y == path.rect.y and grid.rect.y == path.rect.y
  doAssert h.findByText("src", "Button").rect.y <= 55
  doAssert not view.searchOpen and SearchField notin textBoxStates
  if width > 800:
    doAssert h.findByText("Favorites").rect.y <= 12
    for label in [PreviewLabel, TrashLabel, "New file", "New folder"]:
      doAssert h.findByText(label, "Button").rect.y == path.rect.y

  click("src")
  doAssert not view.selection.openRequested and view.selectedPaths == @["/project/src"]
  click("src", double = true)
  doAssert view.selection.openRequested
  view.selection.openRequested = false
  click("a.txt")
  const toggle = when defined(windows): KeyLeftControl else: KeyLeftSuper
  w.pressButton(toggle)
  click("b.txt")
  doAssert view.selectedPaths == @["/project/a.txt", "/project/b.txt"]
  click("a.txt")
  w.releaseButton(toggle)
  doAssert view.selectedPaths == @["/project/b.txt"]
  click("b.txt", button = MouseRight)
  doAssert view.selection.contextRequested and view.selectedPaths == @["/project/b.txt"]
  view.selection.contextRequested = false
  click("List view")
  doAssert view.command == ShowList
  view.browser.listMode = true
  draw()
  doAssert h.findByText("src", "Button").rect.y <= 80
  let pane = sk.semantic.root.findByName(DirectoryFrame)
  doAssert pane != nil and pane.rect.y + pane.rect.h == w.size.y.float32
  click("Sort by Size")
  doAssert view.sort == SortSize and view.descending
  click("Sort by Size")
  doAssert view.browser.listing.entries[1].name == "b.txt"
  doAssert view.selectedPaths == @["/project/b.txt"]
  var changed = project
  changed.entries.delete(1)
  sk.setListing(view, changed)
  doAssert view.selectedPaths == @["/project/b.txt"]
  sk.setListing(view, project)
  click("Find in folder")
  doAssert view.command == FindFiles
  view.command = NoCommand
  sk.openSearch(w, view)
  doAssert editing()
  w.typeText("a.txt")
  draw()
  doAssert h.findByText("List view") == nil and h.findByText("New file") == nil
  doAssert h.findByText("Go to folder") != nil
  doAssert h.findByText("Close search", "Button") != nil
  doAssert h.findByText("a.txt", "Button").rect.y <= 80
  draw()
  doAssert view.browser.listing.entries.len == 1 and view.selection.indices.len == 0
  doAssert view.browser.listing.entries[0].path == "/project/a.txt"
  click("Close search")
  draw()
  doAssert not view.searchOpen and not editing() and view.search == ""
  doAssert view.browser.listing.entries.len == 3
  doAssert h.findByText("List view", "Button") != nil

  # The keyboard shortcut opens the same field. Esc can close an empty one.
  sk.openSearch(w, view)
  draw()
  doAssert view.searchOpen and editing()
  sk.closeSearch(w, view)
  draw()
  doAssert not editing() and h.findByText("Find in folder", "Button") != nil
  view.browser.error = "Folder unavailable"
  draw()
  doAssert h.findByText(view.browser.error) != nil
  view.browser.error = ""
  draw()
  if width > 800:
    click("Expand src")
    doAssert view.navigate.action == ExpandDirectory
    sk.setListing(view, DirectoryListing(path: "/project/src", parent: "/project"), branch = true)
    doAssert view.browser.listing.path == "/project"
    click("Open src")
    doAssert view.navigate.action == BrowseDirectory and view.navigate.path == "/project/src"
  sk.closeFileBrowser(w, view.browser)
  textBoxStates.del(SearchField)
  echo "Desktop interactions passed at width ", width

let builder = desktopAssets().build()
for width in [320, 420, 520, 680, 790, 1080]:
  testDesktop(builder.atlas, width)
