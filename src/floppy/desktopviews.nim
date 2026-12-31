## The local host adds favorites, editable location and filtering, and desktop
## selection semantics around the same virtualized tree and file pane.
import
  std/[os, sets, strutils, tables],
  bumpy, pixie, silky, vmath, silky/internal/inputs,
  desktopassets, directoryfiles, filebrowserviews, localfiles, commands,
  selections

when defined(silkyTesting):
  from silky/semantics import textInputs
else:
  from silky/contexts import textInputs

const
  SearchField* = "filter this folder"
  ToolY = 8'f
  ToolSize = 36'f
  HeaderTop = ToolY + ToolSize + 4
  HeadingHeight = 28'f

when defined(windows):
  import winmenus
else:
  const FavoritePlaces = [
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
    searchOpen*: bool
    sort*: SortField
    descending*, showHidden*: bool
    command*: LocalCommand
    navigate*: FileBrowserInteraction
    columns*: int
    when defined(windows):
      favorites: seq[Favorite]

proc folderTitle*(directory: string): string =
  when defined(windows):
    if directory.len == 3 and directory[1] == ':': return directory
  else:
    if directory == "/": return "Macintosh"
  directory.lastPathPart

proc selectedPaths*(v: DesktopView): seq[string] =
  v.selection.paths(v.browser.listing.entries)

proc clearSearch(v: var DesktopView) =
  v.searchOpen = false
  v.search.setLen(0)
  textBoxStates.del(SearchField)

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

proc openSearch*(sk: Silky, window: auto, v: var DesktopView) =
  ## Capture typing immediately, even before the expanded field's first draw.
  v.searchOpen = true
  if SearchField notin textBoxStates:
    textBoxStates[SearchField] = TextBoxState(singleLine: true, dirty: true)
  sk.selectField(window, SearchField)

proc closeSearch*(sk: Silky, window: auto, v: var DesktopView) =
  sk.leaveEditor(window)
  let filtered = v.search.len > 0
  v.clearSearch()
  if filtered: v.applyFilter(preserve = true)
  sk.requestFrame()

proc drawFavorites(sk: Silky, window: auto, v: var DesktopView, width, height: float32) =
  when defined(windows):
    if v.favorites.len == 0: v.favorites = windowsPlaces()
    template places: untyped = v.favorites
  else:
    template places: untyped = FavoritePlaces
  let
    enabled = not v.browser.loading
    first = ToolY + 28
    total = clamp(int((height - first - 122) / 34), 0, places.len)
    top = first + total.float32 * 34 + 10
  group "locations":
    box 0, 0, width, height
    patch "surface.chats.9patch", 0
    if total > 0:
      text "favorites label":
        box 16, ToolY, width - 32, 28
        font "Section"
        characters "Favorites"
        tint Muted
        textAlign LeftAlign, MiddleAlign
    for i in 0 ..< total:
      let
        (caption, icon, path) = places[i]
        folder = path.expandTilde.normalizedPath
      if sk.control(window, v.browser, "favorite " & caption, caption,
          "local." & icon, rect(8, first + 34 * i.float32, width - 16, 34),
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
    name: string, x, y, width: float32) =
  if width < 1: return
  let current = field == v.sort
  group "sort " & name:
    box x, y, width, HeadingHeight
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
        sk.pos + vec2(x, (HeadingHeight - 20) / 2), Accent)
    discard sk.drawText("Small", name, sk.pos, ink, maxWidth = width - 8,
      maxHeight = HeadingHeight, vAlign = MiddleAlign,
      hAlign = (if field == SortSize: RightAlign else: LeftAlign))
    if hit.isReleased(window):
      v.descending = if current: not v.descending else: field in {SortModified, SortSize}
      v.sort = field
      v.applyFilter(preserve = true)
      sk.requestFrame()

proc drawSearch(sk: Silky, window: auto, v: var DesktopView, x, width: float32) =
  let
    inset = if width >= 170: ToolSize else: 0'f
    fieldWidth = width - inset - ToolSize
  if inset > 0:
    group "search icon":
      box x + 8, ToolY + 8, 20, 20
      image "local.find"
      tint Accent
  group "find":
    box x + inset, ToolY, fieldWidth, ToolSize
    semanticText "Find in folder"
    sk.startCurrentChildren()
    let before = v.search
    textBox(SearchField, v.search, fieldWidth, ToolSize, singleLine = true,
      submitOnEnter = true, centerVertically = true)
    if before != v.search:
      v.applyFilter()
      sk.requestFrame()
    if v.search.len == 0:
      let hint = if fieldWidth >= 130: "Filter this folder" else: "Filter"
      discard sk.drawText("Small", hint, sk.pos + vec2(12, 0), Muted,
        maxWidth = fieldWidth - 16, maxHeight = ToolSize, vAlign = MiddleAlign)
    if textBoxStates[SearchField].submitted:
      sk.leaveEditor(window)
      if v.browser.listing.entries.len > 0: v.selection.select(0)
  if sk.control(window, v.browser, "close search", "Close search", "local.close",
      rect(x + width - ToolSize, ToolY, ToolSize, ToolSize), true):
    sk.closeSearch(window, v)
  elif v.search.len == 0 and not textBoxStates[SearchField].focused:
    v.clearSearch()
    sk.requestFrame()

proc drawToolbar(sk: Silky, window: auto, v: var DesktopView, width: float32) =
  ## Keep the location and search on one row. Give the path more room by
  ## dropping secondary commands first as the window narrows.
  let
    enabled = not v.browser.loading
    loaded = enabled and v.browser.listing.path.len > 0
    selected = v.selection.indices.len
    right = width - 12
    compact = width < 390
    pathX = if compact: 84'f else: 120'f
    actions = if width >= 550: 240'f elif width >= 475: 168'f else: 84'f
    compactSearch = v.searchOpen and actions == 84
    refresh = not compact and not compactSearch
    searchWidth =
      if compactSearch: (right - pathX - 8) * 0.56'f
      else: ToolSize + actions
    searchX = right - searchWidth
    pathWidth = searchX - pathX - (if refresh: ToolSize + 4 else: 8'f)
  template tool(commandId: LocalCommand, label, glyph: string, x: float32,
      available: bool, checked = false) =
    if sk.control(window, v.browser, $commandId, label, glyph,
        rect(x, ToolY, ToolSize, ToolSize), available, selected = checked):
      v.command = commandId

  tool(GoBack, "Back", "browser.back", 6, enabled and v.history.back.len > 0)
  if not compact:
    tool(GoForward, "Forward", "browser.go", 42, enabled and v.history.forward.len > 0)
  tool(GoUp, "Enclosing folder", "browser.up", pathX - 42,
    enabled and v.browser.listing.parent.len > 0)
  group "location":
    box pathX, ToolY, pathWidth, ToolSize
    semanticText "Go to folder"
    sk.startCurrentChildren()
    textBox(PathField, v.browser.pathInput, pathWidth, ToolSize, singleLine = true,
      isEnabled = enabled, submitOnEnter = true, centerVertically = true)
    if enabled and textBoxStates[PathField].submitted and v.browser.pathInput.len > 0:
      v.navigate = FileBrowserInteraction(action: BrowseDirectory, path: v.browser.pathInput)
    elif not textBoxStates[PathField].focused and v.browser.listing.path.len > 0 and
        v.browser.pathInput != v.browser.listing.path:
      v.browser.setFileBrowserPath(v.browser.listing.path)
      sk.requestFrame()
  if refresh:
    tool(RefreshFolder, "Refresh", "browser.refresh", searchX - ToolSize, enabled)
  if v.searchOpen:
    sk.drawSearch(window, v, searchX, searchWidth)
  else:
    tool(FindFiles, "Find in folder", "local.find", searchX, enabled)
    rectangle "view divider":
      box right - 78, ToolY + 7, 1, 22
      tint Edge
    if actions >= 168:
      rectangle "file actions divider":
        box right - actions + 6, ToolY + 7, 1, 22
        tint Edge
      if actions >= 240:
        tool(PreviewSelection, PreviewLabel, "local.preview", right - 228,
          loaded and selected > 0 and (not defined(windows) or selected == 1))
        tool(TrashSelection, TrashLabel, "local.trash", right - 192, loaded and selected > 0)
      tool(NewDocument, "New file", "local.newFile", right - 156, loaded)
      tool(NewFolder, "New folder", "local.newFolder", right - 120, loaded)
    tool(ShowGrid, "Icon view", "browser.grid", right - 72, true, not v.browser.listMode)
    tool(ShowList, "List view", "browser.list", right - 36, true, v.browser.listMode)

proc drawDesktop*(sk: Silky, window: auto, v: var DesktopView, size: Vec2) =
  let
    sidebar = if size.x >= 790: 218'f elif size.x >= 630: 186'f else: 0'f
    width = max(290'f, size.x - sidebar)
    height = size.y
    paneWidth = width - 32
    notice = if v.browser.error.len > 0: v.browser.error
             elif v.browser.loading: v.browser.status
             else: ""
    headingY = HeaderTop + (if notice.len > 0: HeadingHeight else: 0'f)
    listingTop = headingY + (if v.browser.listMode: HeadingHeight else: 0'f) + 4
    listingHeight = max(1'f, height - listingTop)
    enabled = not v.browser.loading
  sk.textStyle = "Small"
  sk.theme.padding = 8
  v.columns = gridColumns(paneWidth, false, v.browser.listMode)
  ui:
    if sidebar > 0:
      sk.drawFavorites(window, v, sidebar, height)
    group "floppy files":
      box sidebar, 0, width, height
      sk.drawToolbar(window, v, width)
      if notice.len > 0:
        text "folder notice":
          box 16, HeaderTop, paneWidth, HeadingHeight
          font "Small"
          characters sk.fitBrowserLabel(notice, "Small", paneWidth)
          semanticText notice
          tint (if v.browser.error.len > 0: rgbx(255, 161, 148, 255) else: Muted)
          textAlign LeftAlign, MiddleAlign
      if v.browser.listMode:
        let
          details = detailWidths(paneWidth)
          sizeX = width - 26 - details.size
          modifiedX = sizeX - details.modified
          kindX = modifiedX - details.kind
        sk.drawHeading(window, v, SortName, "Name", 58, headingY, kindX - 58)
        sk.drawHeading(window, v, SortKind, "Kind", kindX, headingY, details.kind)
        sk.drawHeading(window, v, SortModified, "Date modified", modifiedX, headingY, details.modified)
        sk.drawHeading(window, v, SortSize, "Size", sizeX, headingY, details.size)
      rectangle "file divider":
        box 16, listingTop - 4, paneWidth, 1
        tint Edge
      if v.browser.listing.entries.len == 0 and enabled:
        text "empty listing":
          box 16, listingTop + 30, paneWidth, 24
          font "Default"
          characters (if v.search.len > 0: "No matching items"
            elif v.browser.listing.path.len == 0: "Choose a folder to get started"
            else: "This folder is empty")
          tint Muted
          textAlign CenterAlign, MiddleAlign
      discard sk.drawEntries(window, v.browser,
        rect(16, listingTop, paneWidth, listingHeight), width, false, enabled,
        false, false, false, addr v.selection)
