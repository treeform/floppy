## Standalone macOS host. No path from an embedded browser reaches this module.
import
  std/[os, osproc, sequtils, sets, strutils, tables],
  pixie, silky, vmath,
  desktopassets, desktopviews, directoryfiles, filebrowserviews,
  fileops, localjobs, macdrag, macmenus, selections

{.compile: "folderwatch.m".}
proc watch(path: cstring) {.importc: "floppyWatch".}
proc folderChanged(): bool {.importc: "floppyFolderChanged".}

type Desktop = ref object
  window: Window
  sk: Silky
  view: DesktopView
  worker: Worker
  preview: Process
  dropped: seq[string]
  drawing, done: bool

proc submit(app: Desktop, kind: JobKind, paths: seq[string] = @[],
    name = "", target = "") =
  if app.worker.busy: return
  let folder = if target.len > 0: target else: app.view.browser.listing.path
  if folder.len == 0: return
  app.view.browser.status = case kind
    of ReadFolder, ReadBranch: "Reading folder…"
    of Copy: "Copying items…"
    of Move: "Moving items…"
    of Trash: "Moving to Trash…"
    else: "Updating folder…"
  app.view.browser.error.setLen(0)
  app.view.browser.loading = true
  app.worker.submit(Job(kind: kind, folder: folder, paths: paths, name: name,
    showHidden: app.view.showHidden))
  app.sk.requestFrame()

proc navigate(app: Desktop, path: string, branch = false) =
  if path.len == 0: return
  app.sk.leaveEditor(app.window)
  let
    folder = app.view.browser.listing.path
    expanded = path.expandTilde
    target = if expanded.isAbsolute or folder.len == 0: expanded else: folder / expanded
  app.submit(if branch: ReadBranch else: ReadFolder, target = target)

proc receive(app: Desktop) =
  var reply: Reply
  if not app.worker.poll(reply): return
  app.view.browser.loading = false
  if reply.readError.len > 0:
    app.view.browser.error = reply.readError
    if app.view.browser.listing.path.len > 0:
      app.view.browser.setFileBrowserPath(app.view.browser.listing.path)
  else:
    app.sk.setListing(app.view, move(reply.listing), reply.kind == ReadBranch, reply.focus)
    app.view.browser.error = reply.error
    let folder = app.view.browser.listing.path
    if reply.kind != ReadBranch: watch(folder.cstring)
    app.window.title = (if folder == "/": "/" else: folder.lastPathPart) & " — Floppy"
  app.sk.requestFrame()

proc stopPreview(app: Desktop) =
  if app.preview != nil:
    if app.preview.running: app.preview.terminate()
    discard app.preview.waitForExit()
    app.preview.close()
    app.preview = nil

proc dispatch(app: Desktop, cmd: LocalCommand) =
  if cmd == NoCommand or app.worker.busy: return
  template v: untyped = app.view
  template folder: untyped = v.browser.listing.path
  let count = v.selection.indices.len
  if count == 0 and cmd in {OpenSelection, PreviewSelection, RenameSelection,
      TrashSelection, CopySelection, DuplicateSelection, CopyPath, RevealSelection}: return
  app.sk.requestFrame()
  v.browser.error.setLen(0)
  case cmd
  of NoCommand: discard
  of FindFiles, GoToFolder:
    app.sk.selectField(app.window, if cmd == FindFiles: SearchField else: PathField)
  of GoBack:
    if v.history.back.len > 0: app.navigate(v.history.back[^1])
  of GoForward:
    if v.history.forward.len > 0: app.navigate(v.history.forward[^1])
  of GoUp: app.navigate(v.browser.listing.parent)
  of GoHome: app.navigate(getHomeDir())
  of RefreshFolder: app.navigate(if folder.len > 0: folder else: v.browser.pathInput)
  of ToggleHidden:
    v.showHidden = not v.showHidden
    v.browser.resetTree()
    app.navigate(folder)
  of ShowList, ShowGrid:
    v.browser.listMode = cmd == ShowList
    frameStates.del(DirectoryFrame)
    v.selection.reveal = count > 0
  of OpenSelection:
    if count == 1:
      let entry = v.browser.listing.entries[toSeq(v.selection.indices)[0]]
      if entry.directory: app.navigate(entry.path)
      else: openItem(entry.path)
    else:
      for path in v.selectedPaths: openItem(path)
  of PreviewSelection:
    if app.preview != nil:
      app.stopPreview()
    else:
      app.preview = startProcess("/usr/bin/qlmanage", args = @["-p"] & v.selectedPaths,
        options = {poParentStreams})
  of RevealSelection: revealItems(v.selectedPaths)
  of OpenTerminal:
    if folder.len > 0:
      let process = startProcess("/usr/bin/open", args = ["-a", "Terminal", folder],
        options = {poParentStreams})
      defer: process.close()
      if process.waitForExit() != 0:
        raise newException(IOError, "Could not open Terminal.")
  of NewFolder, NewDocument:
    if folder.len > 0:
      let
        newDir = cmd == NewFolder
        name = promptName(if newDir: "New Folder" else: "New File",
          if newDir: "untitled folder" else: "untitled.txt")
      if name.len > 0: app.submit(if newDir: MakeFolder else: MakeDocument, name = name)
  of RenameSelection:
    if count == 1:
      let
        path = v.selectedPaths[0]
        name = promptName("Rename", path.extractFilename)
      if name.len > 0: app.submit(Rename, @[path], name)
  of TrashSelection:
    let paths = v.selectedPaths
    if confirmTrash(paths.mapIt(it.extractFilename)):
      app.submit(Trash, paths)
  of CopySelection: writeClipboard(v.selectedPaths)
  of CopyPath: setClipboardString(v.selectedPaths.join("\n"))
  of DuplicateSelection: app.submit(Copy, v.selectedPaths)
  of PasteHere, MoveHere:
    let paths = readClipboard()
    if paths.len > 0:
      app.submit(if cmd == MoveHere: Move else: Copy, paths)
    else:
      v.browser.error = "Copy files in Floppy or Finder first."
  of SelectEverything:
    v.selection.clear()
    for i in 0 ..< v.browser.listing.entries.len:
      v.selection.indices.incl(i)

proc keys(app: Desktop) =
  let w = app.window
  template v: untyped = app.view
  let
    cmd = w.buttonDown[KeyLeftSuper] or w.buttonDown[KeyRightSuper]
    shift = w.buttonDown[KeyLeftShift] or w.buttonDown[KeyRightShift]
  if cmd and (w.buttonPressed[KeyW] or w.buttonPressed[KeyQ]):
    app.done = true
    return
  if app.worker.busy: return
  let inField = editing()
  if v.command == NoCommand:
    v.command = shortcutCommand(w, inField)
  if v.command != NoCommand: return
  if w.buttonPressed[KeyEscape]:
    if inField:
      app.sk.leaveEditor(w)
      v.browser.setFileBrowserPath(v.browser.listing.path)
    if v.search.len > 0:
      v.clearSearch()
      v.applyFilter()
    elif not inField:
      v.selection.clear()
    v.browser.error.setLen(0)
    app.sk.requestFrame()
  if inField or cmd: return
  let count = v.browser.listing.entries.len
  if count > 0 and (w.buttonPressed[KeyHome] or w.buttonPressed[KeyEnd]):
    v.selection.select((if w.buttonPressed[KeyHome]: 0 else: count - 1), shift)
    v.selection.reveal = true
    app.sk.requestFrame()
    return
  let delta =
      if w.buttonPressed[KeyUp]: -v.columns
      elif w.buttonPressed[KeyDown]: v.columns
      elif w.buttonPressed[KeyLeft]: -1
      elif w.buttonPressed[KeyRight]: 1
      else: 0
  if delta != 0:
    v.selection.moveCursor(delta, count, shift)
    app.sk.requestFrame()

proc draw(app: Desktop) =
  let
    w = app.window
    sk = app.sk
  sk.uiScale = max(1'f, w.contentScale)
  sk.beginUi(w, w.size)
  sk.clearScreen(Background)
  sk.drawDesktop(w, app.view, w.size.vec2 / sk.uiScale)
  sk.endUi()

proc actions(app: Desktop) =
  template v: untyped = app.view
  defer:
    v.command = NoCommand
    reset(v.navigate)
    v.selection.openRequested = false
    v.selection.contextRequested = false
    v.selection.dragRequested = false
  if app.worker.busy: return
  if app.dropped.len > 0:
    app.submit(Copy, move(app.dropped))
  elif v.navigate.action != NoFileBrowserAction:
    app.navigate(v.navigate.path, v.navigate.action == ExpandDirectory)
  elif v.selection.contextRequested:
    app.sk.leaveEditor(app.window)
    app.dispatch(contextMenu(v.selection.indices.len))
    app.sk.requestFrame()
  elif v.selection.dragRequested:
    discard startDrag(v.selectedPaths)
  elif v.selection.openRequested:
    app.dispatch(OpenSelection)
  else:
    app.dispatch(v.command)

proc frame(app: Desktop) =
  if app.drawing or app.done: return
  app.drawing = true
  defer: app.drawing = false
  let w = app.window
  try:
    app.receive()
    if app.preview != nil and not app.preview.running: app.stopPreview()
    app.view.command = menuCommand()
    app.keys()
    if not w.minimized and app.sk.needsFrame(w):
      app.draw()
      w.swapBuffers()
      updateMenus(app.view.selection.indices.len, editing() or app.worker.busy,
        app.view.showHidden, app.view.browser.listMode,
        app.view.history.back.len > 0, app.view.history.forward.len > 0)
    app.actions()
    if not app.worker.busy and not editing() and not dragActive() and
        not w.buttonDown[MouseLeft] and app.view.browser.error.len == 0 and
        folderChanged():
      app.submit(ReadFolder)
  except CatchableError as error:
    app.view.browser.error = error.msg
    app.sk.requestFrame()

proc screenshot(app: Desktop, path: string) =
  ## Capture only this window, including when launched without a visible UI.
  if fileExists(path) or symlinkExists(path):
    quit("Choose an unused screenshot filename.", 1)
  while app.worker.busy:
    sleep(5)
    app.receive()
  if app.view.browser.error.len > 0: quit(app.view.browser.error, 1)
  app.draw()
  app.draw()
  let
    size = app.window.size
    image = newImage(size.x, size.y)
  glReadBuffer(GL_BACK)
  glReadPixels(0, 0, size.x, size.y, GL_RGBA, GL_UNSIGNED_BYTE, image.data[0].addr)
  image.flipVertical()
  image.writeFile(path)

proc runDesktop*() =
  const Usage = "Usage: floppy [folder] [--icons] [--hidden] [--screenshot=window.png]"
  var folder, capture: string
  let app = Desktop()
  app.view.browser.listMode = true
  for arg in commandLineParams():
    if arg in ["--help", "-h"]: echo Usage; return
    elif arg == "--icons": app.view.browser.listMode = false
    elif arg == "--hidden": app.view.showHidden = true
    elif arg.startsWith("--screenshot="): capture = arg.split('=', 1)[1]
    elif arg.startsWith("-psn_"): discard
    elif folder.len == 0 and not arg.startsWith("-"): folder = arg
    else: quit(Usage, 1)
  if folder.len == 0:
    folder = if getAppDir().endsWith(".app/Contents/MacOS"): getHomeDir() else: getCurrentDir()
  let w = newWindow("Floppy", ivec2(1080, 704), visible = capture.len == 0, vsync = false)
  defer: w.close()
  app.window = w
  w.size = (vec2(1080, 704) * max(1'f, w.contentScale)).ivec2
  w.makeContextCurrent()
  loadExtensions()
  app.sk = newSilky(w, desktopAssets(), max(1'f, w.contentScale))
  app.sk.theme.textColor = Ink
  app.sk.theme.frameFocusColor = Accent
  app.sk.theme.textboxPatch = 8
  app.sk.renderMode = OnDemandRender
  app.worker.start()
  defer:
    watch(nil)
    app.worker.close()
    app.stopPreview()
    app.sk.closeFileBrowser(w, app.view.browser)
  app.view.browser.setFileBrowserPath(folder)
  app.navigate(folder)
  if capture.len > 0:
    app.screenshot(capture)
    return
  installMenus()
  w.onFileDropPaths = proc(paths: seq[string]) =
    if not dragActive() and not app.worker.busy and app.view.browser.listing.path.len > 0:
      app.dropped = paths
      app.sk.requestFrame()
  w.onFrame = proc() = app.frame()
  while not app.done and not w.closeRequested:
    waitEvents(if app.worker.busy: 16 elif w.minimized: 250 else: app.sk.nextFrameDelay(w, 500))
