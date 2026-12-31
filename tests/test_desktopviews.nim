import std/[sets, tables]
import bumpy, pixie, silky, vmath
import silky/[semantics, testwindow]
import ../src/floppy/[desktopassets, desktopviews, directoryfiles, filebrowserviews,
  localfiles, macmenus, selections]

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
  click("src")
  doAssert not view.selection.openRequested and view.selectedPaths == @["/project/src"]
  click("src", double = true)
  doAssert view.selection.openRequested
  view.selection.openRequested = false
  click("a.txt")
  w.pressButton(KeyLeftSuper)
  click("b.txt")
  doAssert view.selectedPaths == @["/project/a.txt", "/project/b.txt"]
  click("a.txt")
  w.releaseButton(KeyLeftSuper)
  doAssert view.selectedPaths == @["/project/b.txt"]
  click("b.txt", button = MouseRight)
  doAssert view.selection.contextRequested and view.selectedPaths == @["/project/b.txt"]
  view.selection.contextRequested = false
  click("List view")
  doAssert view.command == ShowList
  view.browser.listMode = true
  draw()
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
  sk.selectField(w, SearchField)
  draw()
  w.typeText("a.txt")
  draw()
  doAssert view.browser.listing.entries.len == 1 and view.selection.indices.len == 0
  doAssert view.browser.listing.entries[0].path == "/project/a.txt"
  sk.leaveEditor(w)
  view.clearSearch()
  view.applyFilter()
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
for width in [420, 680, 1080]:
  testDesktop(builder.atlas, width)
