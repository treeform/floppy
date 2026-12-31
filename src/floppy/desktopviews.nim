## The local host adds favorites, editable location and filtering, and Finder
## selection semantics around the same virtualized tree and file pane.
import
  std/[os, sets, strutils, tables],
  bumpy, pixie, silky, vmath, silky/internal/inputs,
  desktopassets, directoryfiles, filebrowserviews, localfiles, macmenus,
  selections

when defined(silkyTesting):
  from silky/semantics import textInputs
else:
  from silky/contexts import textInputs

const
  SearchField* = "filter this folder"
  FavoritePlaces = [
    ("Home", "home", "~"), ("Desktop", "desktop", "~/Desktop"),
    ("Documents", "documents", "~/Documents"), ("Downloads", "downloads", "~/Downloads"),
    ("Pictures", "pictures", "~/Pictures"), ("Applications", "applications", "/Applications"),
    ("Volumes", "drive", "/Volumes")
  ]

type
  DesktopView* = object
    browser*: FileBrowserView
    selection*: Selection
    history*: History
    allEntries*: seq[DirectoryEntry]
    search*: string
    sort*: SortField
    descending*, showHidden*: bool
    command*: LocalCommand
    navigate*: FileBrowserInteraction
    columns*: int

proc selectedPaths*(v: DesktopView): seq[string] =
  v.selection.paths(v.browser.listing.entries)

proc clearSearch*(v: var DesktopView) =
  v.search.setLen(0)
  if SearchField in textBoxStates:
    textBoxStates[SearchField].setText("")

proc applyFilter*(v: var DesktopView, preserve = false, focus = "") =
  var keep: HashSet[string]
  if focus.len > 0:
    keep.incl(focus)
  elif preserve:
    keep = v.selectedPaths.toHashSet
  v.selection.clear()
  v.browser.listing.entries =
    if v.search.len == 0 and v.sort == SortName and not v.descending:
      v.allEntries
    else:
      visibleEntries(v.allEntries, v.search, v.sort, v.descending)
  if keep.len > 0:
    for index, entry in v.browser.listing.entries:
      if entry.path in keep:
        v.selection.select(index, toggle = true)
    v.selection.reveal = v.selection.indices.len > 0
  if not preserve: frameStates.del(DirectoryFrame)

proc setListing*(sk: Silky, v: var DesktopView, listing: sink DirectoryListing,
    branch = false, focus = "") =
  if branch:
    sk.showDirectory(v.browser, move(listing), treeOnly = true)
    return
  let
    previous = v.browser.listing.path
    same = previous == listing.path
    keep = if same: v.selectedPaths.toHashSet else: initHashSet[string]()
    y = if same and DirectoryFrame in frameStates: frameStates[DirectoryFrame].scrollPos.y else: 0'f
  if not same or focus.len > 0: v.clearSearch()
  v.history.visit(previous, listing.path)
  sk.showDirectory(v.browser, move(listing))
  v.allEntries = move(v.browser.listing.entries)
  v.selection.clear()
  v.applyFilter(preserve = same, focus = focus)
  if same and focus.len == 0:
    if keep.len > 0:
      for index, entry in v.browser.listing.entries:
        if entry.path in keep:
          v.selection.select(index, toggle = true)
    if DirectoryFrame in frameStates:
      frameStates[DirectoryFrame].scrollPos.y = y

proc editing*(): bool =
  for id in [PathField, SearchField]:
    if id in textBoxStates and textBoxStates[id].focused: return true

proc leaveEditor*(sk: Silky, window: auto) =
  sk.textInputs.stopInput(window)
  for id in [PathField, SearchField]:
    if id in textBoxStates: textBoxStates[id].focused = false

proc selectField*(sk: Silky, window: auto, id: string) =
  sk.leaveEditor(window)
  if id in textBoxStates:
    textBoxStates[id].focus(sk, window, id)
    textBoxStates[id].selectAll()

proc drawFavorites(sk: Silky, window: auto, v: var DesktopView, width, height: float32) =
  let
    enabled = not v.browser.loading
    total = clamp(int((height - 210) / 34), 0, FavoritePlaces.len)
    top = 98 + total.float32 * 34
  group "locations":
    box 0, 0, width, height
    patch "surface.chats.9patch", 0
    group "app mark":
      box 13, 14, 36, 36
      image "disk"
    text "app name":
      box 57, 14, width - 62, 36
      font "Title"
      characters "Floppy"
      tint Ink
      textAlign LeftAlign, MiddleAlign
    if total > 0:
      text "favorites label":
        box 16, 60, width - 32, 28
        font "Section"
        characters "Favorites"
        tint Muted
        textAlign LeftAlign, MiddleAlign
    for i in 0 ..< total:
      let
        (caption, icon, path) = FavoritePlaces[i]
        folder = path.expandTilde.normalizedPath
      if sk.control(window, v.browser, "favorite " & icon, caption,
          "local." & icon, rect(8, 88 + 34 * i.float32, width - 16, 34),
          enabled, selected = folder == v.browser.listing.path, caption = caption):
        v.navigate = FileBrowserInteraction(action: BrowseDirectory, path: folder)
    rectangle "favorites separator":
      box 16, top, width - 32, 1
      tint Edge
  let branch = sk.drawTree(window, v.browser, "Folders",
    rect(0, top + 8, width, max(1'f, height - top - 8)), false, enabled, false)
  if branch.action != NoFileBrowserAction:
    v.navigate = branch

proc drawHeading(sk: Silky, window: auto, v: var DesktopView, field: SortField,
    name: string, x, width: float32) =
  if width < 1: return
  let current = field == v.sort
  group "sort " & name:
    box x, 112, width, 32
    semanticKind "Button"
    semanticText "Sort by " & name
    sk.startCurrentChildren()
    let hit = sk.interact(rect(sk.pos, sk.size), not v.browser.loading)
    if hit in {Hovered, Pressed, Held}:
      sk.cursor = Cursor(kind: PointerCursor)
    let ink = if current: Accent elif hit == Hovered: Ink else: Muted
    if current:
      let x = if field == SortSize: 2'f else: sk.getTextSize("Small", name).x + 4
      sk.drawImage(if v.descending: "browser.down" else: "local.ascending",
        sk.pos + vec2(x, 6), Accent)
    discard sk.drawText("Small", name, sk.pos, ink, maxWidth = width - 8,
      maxHeight = 32, vAlign = MiddleAlign,
      hAlign = (if field == SortSize: RightAlign else: LeftAlign))
    if hit.isReleased(window):
      v.descending = if current: not v.descending else: field in {SortModified, SortSize}
      v.sort = field
      v.applyFilter(preserve = true)
      sk.requestFrame()

proc drawDesktop*(sk: Silky, window: auto, v: var DesktopView, size: Vec2) =
  let
    sidebar = if size.x >= 790: 218'f elif size.x >= 630: 186'f else: 0'f
    width = max(290'f, size.x - sidebar)
    height = size.y
    paneWidth = width - 32
    listingTop = if v.browser.listMode: 149'f else: 121'f
    listingHeight = max(1'f, height - listingTop - 40)
    enabled = not v.browser.loading
    loaded = enabled and v.browser.listing.path.len > 0
    searchWidth = clamp(width * 0.24'f, 110'f, 248'f)
    pathWidth = width - 186 - searchWidth
    searchX = width - searchWidth - 16
    selected = v.selection.indices.len
  sk.textStyle = "Small"
  sk.theme.padding = 8
  v.columns = gridColumns(paneWidth, false, v.browser.listMode)
  ui:
    if sidebar > 0:
      sk.drawFavorites(window, v, sidebar, height)
    group "floppy files":
      box sidebar, 0, width, height
      template tool(commandId: LocalCommand, label, glyph: string, x, y: float32,
          available: bool, checked = false) =
        if sk.control(window, v.browser, $commandId, label, glyph, rect(x, y, 36, 36),
            available, selected = checked):
          v.command = commandId

      tool(GoBack, "Back", "browser.back", 8, 14, enabled and v.history.back.len > 0)
      tool(GoForward, "Forward", "browser.go", 44, 14, enabled and v.history.forward.len > 0)
      tool(GoUp, "Enclosing folder", "browser.up", 80, 14, enabled and v.browser.listing.parent.len > 0)
      let
        narrow = pathWidth < 85
        locationWidth = if narrow: width - 174 else: pathWidth
        searchY = if narrow: 68'f else: 14'f
      group "location":
        box 122, 14, locationWidth, 36
        semanticText "Go to folder"
        sk.startCurrentChildren()
        textBox(PathField, v.browser.pathInput, locationWidth, 36, singleLine = true,
          isEnabled = enabled, submitOnEnter = true, centerVertically = true)
        if enabled and textBoxStates[PathField].submitted and v.browser.pathInput.len > 0:
          v.navigate = FileBrowserInteraction(action: BrowseDirectory, path: v.browser.pathInput)
        elif not textBoxStates[PathField].focused and v.browser.listing.path.len > 0 and
            v.browser.pathInput != v.browser.listing.path:
          v.browser.setFileBrowserPath(v.browser.listing.path)
          sk.requestFrame()
      tool(RefreshFolder, "Refresh", "browser.refresh", 126 + locationWidth, 14, enabled)
      group "find":
        box searchX, searchY, searchWidth, 36
        semanticText "Find in folder"
        sk.startCurrentChildren()
        let before = v.search
        textBox(SearchField, v.search, searchWidth, 36, singleLine = true,
          submitOnEnter = true, centerVertically = true)
        if before != v.search:
          v.applyFilter()
          sk.requestFrame()
        if v.search.len == 0 and not textBoxStates[SearchField].focused:
          sk.drawImage("local.find", sk.pos + vec2(8, 8), Muted)
          discard sk.drawText("Small", "Filter", sk.pos + vec2(35, 0), Muted,
            maxWidth = searchWidth - 38, maxHeight = 36, vAlign = MiddleAlign)
        if textBoxStates[SearchField].submitted:
          sk.leaveEditor(window)
          if v.browser.listing.entries.len > 0: v.selection.select(0)
      let
        last = if narrow: searchX - 8 else: width - 16
        directory = v.browser.listing.path
        title = if directory == "/": "Macintosh" else: directory.lastPathPart
        actions = if last > 490: 237'f elif last > 360: 168'f else: 82'f
        titleWidth = max(1'f, last - actions - 24)
      text "current folder":
        box 20, 65, titleWidth, 40
        font "Title"
        characters sk.fitBrowserLabel(title, "Title", titleWidth)
        tint Ink
        textAlign LeftAlign, MiddleAlign
      if last > 490:
        tool(PreviewSelection, "Quick Look", "local.preview", last - 234, 68, loaded and selected > 0)
        tool(TrashSelection, "Move to Trash", "local.trash", last - 198, 68, loaded and selected > 0)
      if last > 360:
        tool(NewDocument, "New file", "local.newFile", last - 162, 68, loaded)
        tool(NewFolder, "New folder", "local.newFolder", last - 126, 68, loaded)
        rectangle "view divider":
          box last - 82, 74, 1, 22
          tint Edge
      tool(ShowGrid, "Icon view", "browser.grid", last - 72, 68, true, not v.browser.listMode)
      tool(ShowList, "List view", "browser.list", last - 36, 68, true, v.browser.listMode)
      if v.browser.listMode:
        let
          details = detailWidths(paneWidth)
          sizeX = width - 26 - details.size
          modifiedX = sizeX - details.modified
          kindX = modifiedX - details.kind
        sk.drawHeading(window, v, SortName, "Name", 58, kindX - 58)
        sk.drawHeading(window, v, SortKind, "Kind", kindX, details.kind)
        sk.drawHeading(window, v, SortModified, "Date modified", modifiedX, details.modified)
        sk.drawHeading(window, v, SortSize, "Size", sizeX, details.size)
      rectangle "file divider":
        box 16, listingTop - 5, paneWidth, 1
        tint Edge
      if v.browser.listing.entries.len == 0 and enabled:
        text "empty listing":
          box 16, listingTop + 30, paneWidth, 24
          font "Default"
          characters (if v.search.len > 0: "No matching items"
            elif directory.len == 0: "Choose a folder to get started"
            else: "This folder is empty")
          tint Muted
          textAlign CenterAlign, MiddleAlign
      discard sk.drawEntries(window, v.browser,
        rect(16, listingTop, paneWidth, listingHeight), width, false, enabled,
        false, false, false, addr v.selection)
      rectangle "status divider":
        box 0, height - 36, width, 1
        tint Edge
      let
        count = v.browser.listing.entries.len
        message =
          if v.browser.error.len > 0: v.browser.error
          elif v.browser.loading: v.browser.status
          else:
            (if selected > 0: $selected & " selected   /   " else: "") &
            $count & (if v.search.len > 0: " of " & $v.allEntries.len else: "") &
            (if count == 1 and v.search.len == 0: " item" else: " items") &
            (if v.showHidden: "    •    Hidden files visible" else: "")
      text "folder status":
        box 20, height - 35, paneWidth, 34
        font "Small"
        characters sk.fitBrowserLabel(message, "Small", paneWidth)
        semanticText message
        tint (if v.browser.error.len > 0: rgbx(255, 161, 148, 255) else: Muted)
        textAlign LeftAlign, MiddleAlign
