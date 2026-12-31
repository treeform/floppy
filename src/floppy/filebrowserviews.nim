import
  std/[math, monotimes, sets, strutils, tables, times, unicode],
  bumpy, chroma, silky, vmath,
  silky/internal/inputs,
  browsericons, directoryfiles, foldertrees, longpresses, selections, statusviews, transferprogress

when defined(silkyTesting):
  from silky/semantics import textInputs
else:
  from silky/contexts import textInputs

const
  PathField* = "file browser path"
  TreeFrame = "file browser tree"
  DirectoryFrame* = "file browser directory"
  StatusField = "file browser notice"
  BrowserInk = rgbx(238, 238, 238, 255)
  BrowserMuted = rgbx(170, 171, 174, 255)
  BrowserError = rgbx(241, 163, 143, 255)
  BrowserDivider = rgbx(65, 67, 71, 255)
  ToolSize = 40'f
  MenuWidth = 166'f
  MenuRow = 36'f

type
  FileBrowserAction* = enum
    NoFileBrowserAction, CloseFileBrowser, BrowseDirectory, ExpandDirectory,
    DownloadBrowserFile, DragBrowserFile, OpenBrowserTerminal

  FileBrowserInteraction* = object
    action*: FileBrowserAction
    path*, name*: string
    size*: int64

  FileBrowserView* = object
    pathInput*: string
    listing*: DirectoryListing
    tree: FolderTree
    showTree, revealFolder: bool
    listMode*: bool
    pressedControl: string
    loading*: bool
    error*, status*: string
    transfer*: TransferProgress
    selected: string
    menuEntry, pressedEntry: DirectoryEntry
    menuPoint: Vec2
    press: LongPress
    pressOnActions, suppressMenuRelease: bool

proc dismissFileBrowserMenu*(view: var FileBrowserView): bool {.raises: [].} =
  ## Dismisses the selected file's context menu and any associated pointer hold.
  result = view.menuEntry.path.len > 0
  if result:
    reset(view.menuEntry)
    reset(view.pressedEntry)
    view.suppressMenuRelease = false

proc setFileBrowserPath*(view: var FileBrowserView, path: string) =
  ## Synchronizes a navigation action with the native single-line path editor.
  view.pathInput = path
  if PathField in textBoxStates and not textBoxStates[PathField].sameText(path):
    textBoxStates[PathField].setText(path)

proc showDirectory*(sk: Silky, view: var FileBrowserView,
    listing: sink DirectoryListing, keepInput = false, treeOnly = false) =
  ## Caches a folder expansion without disturbing the open directory.
  view.loading = false
  view.error.setLen(0)
  view.tree.visit(listing)
  if treeOnly:
    sk.requestFrame()
    return
  view.revealFolder = true
  view.showTree = false
  if not keepInput:
    view.setFileBrowserPath(listing.path)
  view.listing = move(listing)
  view.selected.setLen(0)
  reset(view.pressedEntry)
  discard view.dismissFileBrowserMenu()
  if DirectoryFrame in frameStates:
    frameStates[DirectoryFrame].scrollPos = vec2(0)
  sk.requestFrame()

proc closeFileBrowser*(sk: Silky, window: auto, view: var FileBrowserView) =
  ## Releases the browser's field and scroll state together with its listing.
  if PathField in textBoxStates and textBoxStates[PathField].focused:
    sk.textInputs.stopInput(window)
  textBoxStates.del(PathField)
  textBoxStates.del(StatusField)
  frameStates.del(DirectoryFrame)
  frameStates.del(TreeFrame)
  reset(view)

proc fitBrowserLabel*(
  sk: Silky,
  value, font: string,
  width: float32,
  keepExtension = false
): string =
  ## Ellipsizes long filenames without breaking their UTF-8 encoding.
  if sk.getTextSize(font, value).x <= width:
    return value
  var
    first = 0
    last = value.runeLen
    suffix = "…"
  if keepExtension:
    let dot = value.rfind('.')
    if dot > 0 and dot < value.high:
      let extension = value[dot .. ^1]
      if sk.getTextSize(font, extension).x < width / 2:
        suffix.add(extension)
        last -= extension.runeLen
  while first < last:
    let
      middle = (first + last + 1) div 2
      candidate = value.runeSubStr(0, middle) & suffix
    if sk.getTextSize(font, candidate).x <= width:
      first = middle
    else:
      last = middle - 1
  if first > 0:
    result = value.runeSubStr(0, first) & suffix

proc fileAction(action: FileBrowserAction, entry: DirectoryEntry):
    FileBrowserInteraction {.raises: [].} =
  ## Keeps transferred paths bound to the original directory entry.
  FileBrowserInteraction(action: action, path: entry.path, name: entry.name, size: entry.size)

proc openFileMenu(view: var FileBrowserView, entry: DirectoryEntry,
    point: Vec2, held = false) {.raises: [].} =
  ## Anchors the file or folder menu at the initiating control.
  view.selected = entry.path
  view.menuEntry = entry
  view.menuPoint = point
  reset(view.pressedEntry)
  view.suppressMenuRelease = held

proc fileMenuBounds(view: FileBrowserView, bounds: Rect, canTerminal: bool): Rect
    {.raises: [].} =
  ## Keeps the file menu inside the panel at each window edge.
  let
    rows = ord(not view.menuEntry.directory) + ord(canTerminal)
    height = 16 + MenuRow * rows.float32
  rect(
    clamp(view.menuPoint.x, bounds.x + 4, max(bounds.x + 4,
      bounds.x + bounds.w - MenuWidth - 4)),
    clamp(view.menuPoint.y, bounds.y + 4, max(bounds.y + 4,
      bounds.y + bounds.h - height - 4)),
    MenuWidth,
    height
  )

proc drawFileMenu(
  sk: Silky,
  window: auto,
  view: var FileBrowserView,
  bounds: Rect,
  canDownload, canTerminal, enabled, menuWasOpen: bool
): FileBrowserInteraction =
  ## Starts a shell in the selected folder or the directory containing a file.
  if view.menuEntry.directory and not canTerminal:
    discard view.dismissFileBrowserMenu()
    return
  if not menuWasOpen:
    sk.requestFrame()
  let
    menu = view.fileMenuBounds(bounds, canTerminal)
    active = enabled and menuWasOpen and not view.suppressMenuRelease
    folder = view.menuEntry.directory
    path = if folder: view.menuEntry.path else: view.listing.path
  group "browse file context menu":
    box menu
    patch "surface.popup.9patch", 14
    if not folder:
      group "download browser file":
        box 8, 8, menu.w - 16, MenuRow
        button "Download", vec2(menu.w - 16, MenuRow), active and canDownload:
          result = fileAction(DownloadBrowserFile, view.menuEntry)
    if canTerminal:
      group "open browser terminal":
        box 8, (if folder: 8'f else: 8 + MenuRow), menu.w - 16, MenuRow
        button "Open terminal here", vec2(menu.w - 16, MenuRow), active:
          result = FileBrowserInteraction(
            action: OpenBrowserTerminal,
            path: path
          )
  if result.action != NoFileBrowserAction:
    discard view.dismissFileBrowserMenu()
  if not window.buttonDown[MouseLeft]:
    view.suppressMenuRelease = false

proc sprite*(sk: Silky, name: string, pos: Vec2, side: float32) =
  ## Reuses the same full-color artwork at tree, list and grid sizes.
  let entry = sk.atlas.entries[name]
  sk.drawQuad(
    pos,
    vec2(side),
    vec2(entry.x.float32, entry.y.float32),
    vec2(entry.width.float32, entry.height.float32),
    rgbx(255, 255, 255, 255)
  )

proc control*(
  sk: Silky,
  window: auto,
  view: var FileBrowserView,
  id, label, icon: string,
  bounds: Rect,
  enabled: bool,
  selected = false,
  caption = ""
): bool =
  ## Handles one labeled icon control, including a press released in one frame.
  group id:
    box bounds
    semanticKind "Button"
    semanticText label
    semanticState enabled = enabled, checked = selected
    sk.startCurrentChildren()
    let
      area = rect(sk.pos, sk.size)
      hit = sk.interact(area, enabled)
      hover = hit in {Hovered, Pressed, Held}
      left = if caption.len > 0: 8'f else: (area.w - 20) / 2
      ink =
        if not enabled: rgbx(103, 105, 110, 255)
        elif selected or hover: BrowserInk
        else: rgbx(194, 197, 204, 255)
    if selected or hover:
      let patch =
        if selected: "sidebar.selected.9patch"
        else: "sidebar.hover.9patch"
      sk.draw9Patch(patch, 7, area.xy + vec2(2), area.wh - vec2(4))
    sk.drawImage(icon, area.xy + vec2(left, (area.h - 20) / 2), ink)
    if caption.len > 0:
      discard sk.drawText("Small", caption, area.xy + vec2(36, 0), ink,
        maxWidth = area.w - 40, maxHeight = area.h, vAlign = MiddleAlign)
    if hover:
      sk.cursor = Cursor(kind: PointerCursor)
      if caption.len == 0 and window.pointerSource != TouchPointer:
        sk.hover = true
        sk.tooltipAnchor = area
        if sk.shouldShowTooltip():
          tooltip label
    if hit == Pressed:
      view.pressedControl = id
    result = hit.isReleased(window) and view.pressedControl == id

proc drawTree*(
  sk: Silky,
  window: auto,
  view: var FileBrowserView,
  computer: string,
  bounds: Rect,
  compact, enabled, canTerminal: bool,
  backLabel = ""
): FileBrowserInteraction =
  ## Renders the folder hierarchy below the optional host return control.
  let
    touch = window.pointerSource == TouchPointer or defined(ios)
    rowHeight = if touch: 44'f else: 34'f
    disclosure = if touch: 36'f else: 24'f
    top = if backLabel.len > 0: 104'f else: 40'f
    height = max(1'f, bounds.h - top - 8)
    width = bounds.w - 16
    count = view.tree.rows.len
  let currentFolder = folderPath(view.listing.path)
  if view.revealFolder:
    view.revealFolder = false
    let frame = frameStates.mgetOrPut(TreeFrame, FrameState())
    for index, row in view.tree.rows:
      if row.path == currentFolder:
        let offset = index.float32 * rowHeight
        frame.scrollPos.y = clamp(frame.scrollPos.y,
          max(0'f, offset + rowHeight - height), offset)
        break
  group "folder sidebar":
    box bounds
    patch "surface.chats.9patch", 0
    if backLabel.len > 0 and sk.control(window, view, "return to host", backLabel,
      "browser.back", rect(8, 12, 146, ToolSize), enabled,
      caption = backLabel):
        result.action = CloseFileBrowser
    if compact and sk.control(window, view, "show files", "Show files",
      "browser.tree", rect(bounds.w - 52, 12, ToolSize, ToolSize), enabled,
      selected = true):
        view.showTree = false
        sk.requestFrame()
    text "folder computer":
      box 16, top - 38, bounds.w - 32, 30
      font (if backLabel.len > 0: "Heading" else: "Section")
      characters sk.fitBrowserLabel(computer, "Heading", bounds.w - 32)
      semanticText computer
      tint (if backLabel.len > 0: BrowserInk else: BrowserMuted)
      textAlign LeftAlign, MiddleAlign
    var
      toggle: string
      expand: bool
    frame TreeFrame:
      box 6, top, bounds.w - 6, height
      patch ""
      horizontalPadding 0
      verticalPadding 0
      layout TopToBottom
      itemSpacing 0
      group "folder tree":
        size width, rowHeight * count.float32
        sk.startCurrentChildren()
        let
          first = max(0, floor((sk.clipRect.y - sk.pos.y) / rowHeight).int)
          last = min(count, ceil(
            (sk.clipRect.y + sk.clipRect.h - sk.pos.y) / rowHeight
          ).int)
        for index in first ..< last:
          let
            row = view.tree.rows[index]
            y = index.float32 * rowHeight
            indent = min(row.depth.float32 * 14, width - disclosure - 92)
            start = indent + disclosure
            nameWidth = width - start - 32
            current = row.path == currentFolder
            active = enabled and not view.loading
            key = "folder " & row.path
          group key:
            box 0, y, width, rowHeight
            sk.startCurrentChildren()
            let
              area = rect(sk.pos, sk.size)
              hover = sk.mousePos.overlaps(area) and
                sk.mousePos.overlaps(sk.clipRect)
            if current:
              sk.draw9Patch("sidebar.selected.9patch", 7, area.xy, area.wh)
            elif hover and active:
              sk.draw9Patch("sidebar.hover.9patch", 7, area.xy, area.wh)
            if active and canTerminal and hover and
              window.buttonPressed[MouseRight]:
                view.openFileMenu(
                  DirectoryEntry(
                    name: row.name,
                    path: row.path,
                    directory: true
                  ),
                  sk.mousePos
                )
            if not row.loaded or row.hasChildren:
              let
                verb = if row.expanded: "Collapse " else: "Expand "
                icon = if row.expanded: "browser.down" else: "browser.right"
              if sk.control(window, view, "disclose " & row.path,
                verb & row.name, icon,
                rect(indent, 0, disclosure, rowHeight), active):
                  if row.loaded:
                    toggle = row.path
                    expand = not row.expanded
                  else:
                    result = FileBrowserInteraction(
                      action: ExpandDirectory, path: row.path)
            group "open folder":
              box start, 0, width - start, rowHeight
              semanticKind "Button"
              semanticText "Open " & row.name
              sk.startCurrentChildren()
              let hit = sk.interact(rect(sk.pos, sk.size), active)
              if hit in {Pressed, Held, Hovered}:
                sk.cursor = Cursor(kind: PointerCursor)
              if hit == Pressed:
                view.pressedControl = key
              if hit.isReleased(window) and view.pressedControl == key:
                result = FileBrowserInteraction(
                  action: BrowseDirectory, path: row.path)
              sk.sprite("browser.folder",
                sk.pos + vec2(0, (rowHeight - 20) / 2), 20)
              text "folder name":
                box 26, 0, nameWidth, rowHeight
                font "Small"
                characters sk.fitBrowserLabel(row.name, "Small", nameWidth)
                textAlign LeftAlign, MiddleAlign
                tint BrowserInk
        # The label and disclosure share one row in the scroll extent.
        sk.stretchAt = sk.pos + sk.size
    if toggle.len > 0:
      view.tree.setExpanded(toggle, expand)
      sk.requestFrame()

proc gridColumns*(width: float32, compact, listMode: bool): int =
  if listMode: 1
  else: max(1, int((width - 10) / (if compact: 96'f else: 122'f)))

proc detailWidths*(width: float32): tuple[kind, modified, size: float32] =
  ## Drop secondary columns first when the file pane narrows.
  ((if width >= 600: 120'f else: 0'f),
   (if width >= 420: 164'f else: 0'f),
   (if width >= 360: 86'f else: 60'f))

proc drawEntries*(
  sk: Silky, window: auto, view: var FileBrowserView, area: Rect,
  availableWidth: float32, compact, canNavigate, canDownload, canDrag, canTerminal: bool,
  selection: ptr Selection = nil
): FileBrowserInteraction =
  ## Both hosts virtualize the same rows and grid. A supplied desktop selection
  ## handles multiple files and double clicks instead of remote actions.
  let
    desktop = selection != nil
    touch = window.pointerSource == TouchPointer
    touchSize = touch or defined(ios)
    point = sk.mousePos
    rightPressed = window.buttonPressed[MouseRight]
    nowMs = getMonoTime().ticks div 1_000_000
    extend = window.buttonDown[KeyLeftShift] or window.buttonDown[KeyRightShift]
    toggle =
      when defined(windows): window.buttonDown[KeyLeftControl] or window.buttonDown[KeyRightControl]
      else: window.buttonDown[KeyLeftSuper] or window.buttonDown[KeyRightSuper]
    width = area.w
    actionWidth = if desktop: 0'f elif touchSize: 44'f else: 36'f
    details = detailWidths(width)
    sizeWidth = details.size
    modifiedWidth = if desktop and view.listMode: details.modified else: 0'f
    kindWidth = if desktop and view.listMode: details.kind else: 0'f
    rowWidth = max(1'f, width - 10)
    count = view.listing.entries.len
    columns = gridColumns(width, compact, view.listMode)
    rows = (count + columns - 1) div columns
    cellWidth = rowWidth / columns.float32
    rowHeight =
      if not view.listMode: 108'f
      elif touchSize: 48'f
      elif desktop: 34'f
      else: 40'f
    labelWidth =
      if view.listMode:
        max(1'f, rowWidth - 42 - actionWidth - sizeWidth - modifiedWidth - kindWidth)
      else: cellWidth - 8
  var overEntry = false
  if desktop:
    if selection.reveal:
      selection.reveal = false
      let
        scroll = frameStates.mgetOrPut(DirectoryFrame, FrameState())
        y = (selection.cursor div columns).float32 * rowHeight
      scroll.scrollPos.y = clamp(scroll.scrollPos.y, max(0'f, y + rowHeight - area.h), y)
    if view.pressedEntry.path.len > 0 and window.buttonDown[MouseLeft] and
        (point - view.press.origin).length >= LongPressSlop:
      selection.dragRequested = true
      reset(view.pressedEntry)
  defer:
    if desktop and (not window.buttonDown[MouseLeft] or not canNavigate):
      reset(view.pressedEntry)
      view.pressedControl.setLen(0)
  frame DirectoryFrame:
    box area
    patch ""
    horizontalPadding 0
    verticalPadding 0
    layout TopToBottom
    itemSpacing 0
    group "directory contents":
      size rowWidth, rowHeight * rows.float32
      sk.startCurrentChildren()
      let
        first = max(0, floor((sk.clipRect.y - sk.pos.y) / rowHeight).int)
        last = min(rows, ceil(
          (sk.clipRect.y + sk.clipRect.h - sk.pos.y) / rowHeight
        ).int)
      for index in first * columns ..< min(count, last * columns):
        let
          entry = view.listing.entries[index]
          x = (index mod columns).float32 * cellWidth
          y = (index div columns).float32 * rowHeight
        group "directory entry " & $index:
          box x, y, cellWidth, rowHeight
          semanticKind "Button"
          semanticText entry.name
          sk.startCurrentChildren()
          let
            row = rect(sk.pos, sk.size)
            actions = not desktop and view.listMode and (canTerminal or not entry.directory)
            main = rect(row.x, row.y,
              row.w - (if actions: actionWidth else: 0'f), row.h)
            canOpenMenu = canTerminal or (canDownload and not entry.directory)
            over = point.overlaps(row) and point.overlaps(sk.clipRect)
            active = canNavigate and not view.loading and
              result.action == NoFileBrowserAction and
              view.menuEntry.path.len == 0
            interaction = sk.interact(main, active)
          if over: overEntry = true
          if (desktop and index in selection.indices) or
              (not desktop and entry.path == view.selected):
            sk.draw9Patch("sidebar.selected.9patch", 7, row.xy, row.wh)
          elif over and active:
            sk.draw9Patch("sidebar.hover.9patch", 7, row.xy, row.wh)
            if not desktop and not touch and entry.directory:
              sk.cursor = Cursor(kind: PointerCursor)
            elif not desktop and not touch and canDrag and point.overlaps(main):
              sk.cursor = Cursor(kind: OpenHandCursor)
          let
            side = if view.listMode: 22'f else: 44'f
            iconOffset =
              if view.listMode: vec2(9, (rowHeight - side) / 2)
              else: vec2((cellWidth - side) / 2, 12)
          sk.sprite(browserIcon(entry.name, entry.directory),
            row.xy + iconOffset, side)
          let name = sk.fitBrowserLabel(
            entry.name, "Small", labelWidth, keepExtension = not entry.directory
          )
          if active and over and not touch and name != entry.name:
            sk.hover = true
            sk.tooltipAnchor = row
            if sk.shouldShowTooltip():
              tooltip sk.fitBrowserLabel(entry.name, "Small", availableWidth - 40)
          text "entry name":
            if view.listMode:
              box 42, 0, labelWidth, rowHeight
              textAlign LeftAlign, MiddleAlign
            else:
              box 4, 60, labelWidth, 20
              textAlign CenterAlign, MiddleAlign
            font "Small"
            characters name
            tint BrowserInk
          if interaction == Pressed:
            let origin = point - window.mouseDelta.vec2 / sk.uiScale
            if origin.overlaps(main) and origin.overlaps(sk.clipRect):
              view.press = beginLongPress(origin, nowMs)
              view.pressedEntry = entry
              view.pressOnActions = false
              if desktop:
                selection.doubleClick = window.buttonPressed[DoubleClick] and
                  index in selection.indices
                if not (index in selection.indices and not extend and not toggle):
                  selection[].select(index, extend, toggle)
                sk.requestFrame()
              elif touch and canOpenMenu:
                sk.requestFrame(LongPressDelay.int)
          if interaction.isReleased(window) and not view.pressOnActions and
            view.pressedEntry.path == entry.path:
              if desktop:
                if not extend and not toggle:
                  selection[].select(index)
                  selection.openRequested = selection.doubleClick
                sk.requestFrame()
              elif entry.directory:
                result = fileAction(BrowseDirectory, entry)
              elif not view.listMode and canOpenMenu:
                view.openFileMenu(entry, vec2(row.x, row.y + row.h))
              else:
                view.selected = entry.path
          if not entry.directory:
            text "entry size":
              if view.listMode:
                box rowWidth - actionWidth - sizeWidth, 0, sizeWidth - 8,
                  rowHeight
                textAlign RightAlign, MiddleAlign
              else:
                box 4, 80, labelWidth, 18
                textAlign CenterAlign, MiddleAlign
              font "Small"
              characters sizeLabel(entry.size)
              tint BrowserMuted
          if modifiedWidth > 0:
            text "entry modified":
              box rowWidth - sizeWidth - modifiedWidth, 0, modifiedWidth - 10, rowHeight
              font "Small"
              characters fromUnix(entry.modified).local.format("MMM d, yyyy  HH:mm")
              textAlign LeftAlign, MiddleAlign
              tint BrowserMuted
          if kindWidth > 0:
            text "entry kind":
              box rowWidth - sizeWidth - modifiedWidth - kindWidth, 0, kindWidth - 10, rowHeight
              font "Small"
              characters sk.fitBrowserLabel(entry.kindLabel, "Small", kindWidth - 10)
              textAlign LeftAlign, MiddleAlign
              tint BrowserMuted
          if actions:
            group "file actions":
              box rowWidth - actionWidth, 0, actionWidth, rowHeight
              semanticKind "Button"
              semanticText "Actions for " & entry.name
              sk.startCurrentChildren()
              let
                actionRect = rect(sk.pos, sk.size)
                action = sk.interact(actionRect, active and canOpenMenu)
              discard sk.drawText("Heading", "…", sk.pos, BrowserMuted,
                maxWidth = actionWidth, maxHeight = rowHeight,
                hAlign = CenterAlign, vAlign = MiddleAlign)
              if action == Pressed:
                let origin = point - window.mouseDelta.vec2 / sk.uiScale
                if origin.overlaps(actionRect) and
                  origin.overlaps(sk.clipRect):
                    view.press = beginLongPress(origin, nowMs)
                    view.pressedEntry = entry
                    view.pressOnActions = true
              if action.isReleased(window) and view.pressOnActions and
                view.pressedEntry.path == entry.path:
                  view.openFileMenu(entry, vec2(actionRect.x, row.y + row.h))
          if active and rightPressed and over:
            if desktop:
              if index notin selection.indices:
                selection[].select(index)
              selection.contextRequested = true
            elif canOpenMenu:
              view.openFileMenu(entry, point)
      # Only the number of rows determines the height of the grid.
      sk.stretchAt = sk.pos + sk.size
  if desktop and canNavigate and not overEntry and
      (rightPressed or window.buttonPressed[MouseLeft]) and point.overlaps(
        rect(sk.pos + area.xy, vec2(rowWidth, area.h))):
    selection[].clear()
    selection.contextRequested = rightPressed
    sk.requestFrame()

proc drawFileBrowser*(
  sk: Silky,
  window: auto,
  view: var FileBrowserView,
  computer: string,
  bounds: Rect,
  sidebarWidth: float32,
  compact, canDownload, canDrag: bool,
  enabled = true,
  canTerminal = false,
  backLabel = "Back"
): FileBrowserInteraction =
  ## Presents a directory and resolves one browser action.
  let
    point = sk.mousePos
    touch = window.pointerSource == TouchPointer
    leftPressed = window.buttonPressed[MouseLeft]
    leftDown = window.buttonDown[MouseLeft]
    leftReleased = window.buttonReleased[MouseLeft]
    rightPressed = window.buttonPressed[MouseRight]
    nowMs = getMonoTime().ticks div 1_000_000
    menuWasOpen = view.menuEntry.path.len > 0
    savedStyle = sk.textStyle
    savedPadding = sk.theme.padding
    treeVisible = not compact or view.showTree
    treeWidth = if compact: 0'f else: sidebarWidth
    mainWidth = bounds.w - treeWidth
    terminalWidth = if canTerminal: ToolSize else: 0'f
    inset = if compact: 8'f else: 22'f
    width = max(1'f, mainWidth - 2 * inset)
    pathWidth = max(1'f, width - 2 * ToolSize - 8)
    touchSize = touch or defined(ios)
    actionWidth = if touchSize: 44'f else: 36'f
    sizeWidth = if width >= 360: 86'f else: 60'f
    notice =
      if view.loading: "Loading folder…"
      elif view.error.len > 0: view.error
      elif view.transfer.label.len > 0: view.transfer.caption()
      elif view.status.len > 0: view.status
      elif view.listing.truncated:
        "Showing " & $view.listing.entries.len & " items. This folder has more entries."
      else: ""
    noticeHeight =
      if view.loading: 38'f
      else: sk.measureStatus(StatusField, notice, width, maxLines = 2)
    count = view.listing.entries.len
    rowWidth = max(1'f, width - 10)
    pathTop = if compact: 56'f else: 64'f
    listingTop = pathTop + (if view.listMode: 80'f else: 60'f)
    listingHeight = max(1'f, bounds.h - listingTop - noticeHeight - 8)
    labelWidth = max(1'f, rowWidth - 42 - actionWidth - sizeWidth)
  defer:
    if leftReleased or not leftDown or not enabled:
      view.pressedControl.setLen(0)
      reset(view.pressedEntry)
    sk.theme.padding = savedPadding
    sk.textStyle = savedStyle
  if menuWasOpen and (leftPressed or rightPressed) and
    not point.overlaps(view.fileMenuBounds(bounds, canTerminal)):
      discard view.dismissFileBrowserMenu()
  if view.pressedEntry.path.len > 0 and not leftReleased:
    if not enabled or not leftDown or not window.focused:
      reset(view.pressedEntry)
    elif touch and not view.pressOnActions and
      (canTerminal or (canDownload and not view.pressedEntry.directory)):
        case view.press.updateLongPress(
          point, leftDown, leftReleased, sk.touchScrolling(), nowMs
        )
        of HeldPress:
          view.openFileMenu(view.pressedEntry, point, held = true)
        of WaitingPress:
          sk.requestFrame(view.press.longPressFrameDelay(nowMs))
        of ReleasedPress, CancelledPress:
          reset(view.pressedEntry)
    elif not touch:
      let delta = point - view.press.origin
      if max(abs(delta.x), abs(delta.y)) >= LongPressSlop:
        if canDrag and not view.pressOnActions and
          not view.pressedEntry.directory:
            result = fileAction(DragBrowserFile, view.pressedEntry)
        reset(view.pressedEntry)
  let
    headersEnabled = enabled and not menuWasOpen and view.menuEntry.path.len == 0
    canNavigate = headersEnabled and result.action == NoFileBrowserAction
  sk.theme.padding = 8
  sk.textStyle = "Small"
  if noticeHeight > 0:
    let
      noticeX = bounds.x + treeWidth + inset
      noticeY = bounds.y + bounds.h - noticeHeight - 8
    if view.loading:
      group "loading directory":
        box noticeX, noticeY, width, noticeHeight
        semanticKind "Status"
        semanticText notice
        group "directory spinner":
          box 8, 11, 16, 16
          image "status.connecting." & $((nowMs div 83) mod 12)
        text "directory loading notice":
          box 30, 0, width - 38, noticeHeight
          font "Small"
          characters notice
          textAlign LeftAlign, MiddleAlign
          tint BrowserMuted
        sk.requestFrame(83)
    else:
      group "directory notice":
        box noticeX, noticeY, width, noticeHeight
        sk.drawStatus(window, StatusField, notice, width, noticeHeight,
          if view.error.len > 0: BrowserError else: BrowserMuted)
        if view.error.len == 0 and view.transfer.label.len > 0:
          sk.drawTransferBar(window, view.transfer, width, noticeHeight - 6)
  if treeVisible:
    let
      treeHeight =
        if compact and noticeHeight > 0: bounds.h - noticeHeight - 8
        else: bounds.h
      treeAction = sk.drawTree(
        window,
        view,
        computer,
        rect(bounds.x, bounds.y, sidebarWidth, treeHeight),
        compact,
        canNavigate,
        canTerminal,
        backLabel
      )
    if treeAction.action != NoFileBrowserAction:
      result = treeAction
    if compact:
      if view.menuEntry.path.len > 0:
        result = sk.drawFileMenu(
          window,
          view,
          bounds,
          canDownload,
          canTerminal,
          enabled,
          menuWasOpen
        )
      return
  group "file browser":
    box bounds.x + treeWidth, bounds.y, mainWidth, bounds.h
    if compact:
      if backLabel.len > 0 and sk.control(window, view, "return to host", backLabel,
        "browser.back", rect(4, 8, ToolSize, ToolSize), headersEnabled):
          result.action = CloseFileBrowser
      if sk.control(window, view, "show folders", "Show folders",
        "browser.tree", rect(44, 8, ToolSize, ToolSize), headersEnabled):
          view.showTree = true
          view.revealFolder = true
          sk.textInputs.stopInput(window)
          sk.requestFrame()
      let titleWidth = mainWidth - 140 - terminalWidth
      text "browser computer":
        box 88, 8, titleWidth, ToolSize
        font "Heading"
        characters sk.fitBrowserLabel(computer, "Heading", titleWidth)
        semanticText computer
        textAlign LeftAlign, MiddleAlign
        tint BrowserInk
    else:
      text "browser title":
        box inset, 12, 70, ToolSize
        font "MarkdownH1"
        characters "Files"
        textAlign LeftAlign, MiddleAlign
        tint BrowserInk
      if view.listing.path.len > 0:
        text "item count":
          box inset + 72, 15, width - 180 - terminalWidth, ToolSize
          font "Small"
          characters $count & (if count == 1: " item" else: " items")
          textAlign LeftAlign, MiddleAlign
          tint BrowserMuted
    let
      modeY = if compact: 8'f else: 12'f
      modeX = mainWidth - inset - ToolSize
      terminalX = modeX - (if compact: ToolSize else: 2 * ToolSize)
    if canTerminal and sk.control(
      window,
      view,
      "folder terminal",
      "Open terminal in current folder",
      "browser.terminal",
      rect(terminalX, modeY, ToolSize, ToolSize),
      canNavigate and not view.loading and view.listing.path.len > 0
    ):
      result = FileBrowserInteraction(
        action: OpenBrowserTerminal,
        path: view.listing.path
      )
    var listMode = view.listMode
    if not compact or view.listMode:
      let gridX = if compact: modeX else: modeX - ToolSize
      if sk.control(window, view, "grid view", "Grid view", "browser.grid",
        rect(gridX, modeY, ToolSize, ToolSize), headersEnabled,
        selected = not view.listMode):
          listMode = false
    if not compact or not view.listMode:
      if sk.control(window, view, "list view", "List view", "browser.list",
        rect(modeX, modeY, ToolSize, ToolSize), headersEnabled,
        selected = view.listMode):
          listMode = true
    if sk.control(window, view, "parent directory", "Parent folder",
      "browser.up", rect(inset, pathTop, ToolSize, ToolSize),
      canNavigate and not view.loading and view.listing.parent.len > 0):
        result = FileBrowserInteraction(action: BrowseDirectory,
          path: view.listing.parent)
    group "directory path input":
      box inset + ToolSize + 4, pathTop, pathWidth, ToolSize
      semanticText "Directory path"
      sk.startCurrentChildren()
      textBox(
        PathField,
        view.pathInput,
        pathWidth,
        ToolSize,
        singleLine = true,
        isEnabled = headersEnabled,
        submitOnEnter = true,
        centerVertically = true
      )
      if canNavigate and view.pathInput.len > 0 and
        textBoxStates[PathField].submitted:
          result = FileBrowserInteraction(action: BrowseDirectory,
            path: view.pathInput)
    let refresh = view.pathInput == view.listing.path
    if sk.control(window, view, "go to directory",
      (if refresh: "Refresh folder" else: "Go to folder"),
      (if refresh: "browser.refresh" else: "browser.go"),
      rect(modeX, pathTop, ToolSize, ToolSize),
      canNavigate and view.pathInput.len > 0):
        result = FileBrowserInteraction(action: BrowseDirectory,
          path: view.pathInput)
    if view.listMode:
      text "file name column":
        box inset + 42, listingTop - 30, labelWidth, 26
        font "Small"
        characters "Name"
        textAlign LeftAlign, MiddleAlign
        tint BrowserMuted
      text "file size column":
        box inset + rowWidth - actionWidth - sizeWidth, listingTop - 30,
          sizeWidth - 8, 26
        font "Small"
        characters "Size"
        textAlign RightAlign, MiddleAlign
        tint BrowserMuted
    rectangle "file browser column divider":
      box inset, listingTop - 5, width, 1
      tint BrowserDivider
    if count == 0 and not view.loading:
      text "empty directory":
        box inset + 10, listingTop + 16, width - 20, 30
        font "Small"
        characters(
          if view.listing.path.len > 0: "This folder is empty."
          elif view.error.len == 0: "Enter a folder path."
          else: ""
        )
        textAlign CenterAlign, MiddleAlign
        tint BrowserMuted
    let entryAction = sk.drawEntries(window, view,
      rect(inset, listingTop, width, listingHeight), bounds.w, compact,
      canNavigate and result.action == NoFileBrowserAction, canDownload, canDrag, canTerminal)
    if entryAction.action != NoFileBrowserAction:
      result = entryAction
    if listMode != view.listMode:
      view.listMode = listMode
      frameStates.del(DirectoryFrame)
      sk.requestFrame()
  if view.menuEntry.path.len > 0:
    result = sk.drawFileMenu(
      window,
      view,
      bounds,
      canDownload,
      canTerminal,
      enabled,
      menuWasOpen
    )

proc resetTree*(view: var FileBrowserView) =
  ## Hidden-file and scope changes invalidate even collapsed branches.
  reset(view.tree)
  frameStates.del(TreeFrame)
