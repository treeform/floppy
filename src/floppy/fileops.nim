## Local file actions. All changes take literal absolute paths. Destination
## names are single components, never nested paths or shell commands.
import std/[os, sets, strutils, unicode]

when defined(windows):
  import winfiles, winops, winshell
else:
  import std/[oserrors, posix]
  const FileOpsHeader = currentSourcePath().parentDir / "fileops.h"
  {.compile("fileops.m", "-fobjc-arc").}
  {.passL: "-framework AppKit".}

  proc transfer(source, dest: cstring, move: cint): cstring
    {.importc: "floppyTransfer", header: FileOpsHeader.}
  proc trash(path: cstring): cstring
    {.importc: "floppyTrash", header: FileOpsHeader.}
  proc launch(path: cstring): cstring
    {.importc: "floppyOpen", header: FileOpsHeader.}
  proc reveal(paths: cstringArray, count: cint)
    {.importc: "floppyReveal", header: FileOpsHeader.}
  proc pasteboardWrite(paths: cstringArray, count: cint): cstring
    {.importc: "floppyWriteClipboard", header: FileOpsHeader.}
  proc pasteboardRead(context: pointer, receive: proc(ctx: pointer, path: cstring) {.cdecl.})
    {.importc: "floppyReadClipboard", header: FileOpsHeader.}
  proc free(message: cstring) {.importc, header: "<stdlib.h>".}

  proc check(message: cstring) =
    if message != nil:
      let description = $message
      free(message)
      raise newException(IOError, description)

  proc transfer(source, target: string, move: bool) =
    check transfer(source.cstring, target.cstring, move.cint)

  proc folderParent(path: string): string = path.parentDir
  proc resolvedFolder(path: string): string = path.expandFilename

proc checkPath(path: string) =
  if not path.isAbsolute or '\0' in path or path.validateUtf8() >= 0:
    raise newException(IOError, "Expected an absolute file path.")
  when defined(windows): validatePath(path)

proc checkName(name: string) =
  if name in ["", ".", ".."] or '/' in name or '\0' in name or
      name.validateUtf8() >= 0:
    raise newException(IOError, "Enter a single file or folder name.")
  when defined(windows): validateName(name)

proc checkItem(path: string): PathComponent =
  checkPath(path)
  checkName(path.extractFilename)
  when defined(windows):
    if path.folderParent.len == 0:
      raise newException(IOError, "Select an item inside a drive or share.")
  getFileInfo(path, followSymlink = false).kind

proc childPath(parent, name: string): string =
  checkPath(parent)
  checkName(name)
  parent / name

proc createFolder*(parent, name: string): string =
  ## Fail on any collision, even if an existing item is already a folder.
  result = childPath(parent, name)
  when defined(windows):
    makeDirectory(result)
  else:
    if mkdir(result.cstring, Mode(0o777)) != 0:
      raiseOSError(osLastError(), result)

proc createDocument*(parent, name: string): string =
  ## Exclusive creation also protects existing symlinks and their targets.
  result = childPath(parent, name)
  when defined(windows):
    makeFile(result)
  else:
    let fd = posix.open(result.cstring, O_CREAT or O_EXCL or O_WRONLY, Mode(0o666))
    if fd < 0 or posix.close(fd) != 0:
      raiseOSError(osLastError(), result)

proc renameItem*(path, name: string): string =
  discard checkItem(path)
  result = childPath(path.folderParent, name)
  if path != result:
    transfer(path, result, true)

proc pathKey(path: string): string =
  when defined(windows): path.normalizedPath.toLower
  else: path

proc occupied(path: string, planned: HashSet[string]): bool =
  path.pathKey in planned or path.symlinkExists or path.fileExists or path.dirExists

proc duplicatePath(path: string, folder: bool, planned: HashSet[string]): string =
  let
    parts = path.splitFile
    stem = if folder: path else: parts.dir / parts.name
    suffix = if folder: "" else: parts.ext
  result = stem & " copy" & suffix
  var number = 2
  while result.occupied(planned):
    result = stem & " copy " & $number & suffix
    inc number

proc transferItems*(paths: seq[string], destDir: string, cut: bool) =
  ## Preflight the batch before touching any item. Both platforms also refuse
  ## overwrites at execution time if a destination appears during the transfer.
  checkPath(destDir)
  if not destDir.dirExists:
    raise newException(IOError, "Choose a destination folder.")
  let
    destination = when defined(windows): destDir.fullPath else: destDir.expandFilename
    resolved = destination.resolvedFolder
  var
    planned: HashSet[string]
    moves: seq[tuple[source, target: string]]
  for source in paths:
    let
      kind = source.checkItem()
      sameFolder = sameFile(source.folderParent, destination)
    if cut and sameFolder:
      continue
    if kind == pcDir:
      let folder = source.resolvedFolder
      if resolved == folder or resolved.startsWith(folder & DirSep):
        raise newException(IOError, "A folder cannot be placed inside itself.")
    let
      folder = kind == pcDir and (defined(windows) or not source.toLowerAscii.endsWith(".app"))
      target = if sameFolder: source.duplicatePath(folder, planned)
               else: destination / source.extractFilename
    if target.occupied(planned):
      raise newException(IOError, "An item named “" & target.extractFilename &
        "” already exists in the destination.")
    planned.incl(target.pathKey)
    moves.add((source, target))

  for (source, target) in moves:
    transfer(source, target, cut)

proc trashItems*(paths: seq[string]) =
  ## Never fall back to permanent removal if the volume has no Trash.
  for path in paths:
    discard path.checkItem()
  for path in paths:
    when defined(windows): recycle(path)
    else: check trash(path.cstring)

proc openItem*(path: string) =
  checkPath(path)
  when defined(windows): launch(path)
  else: check launch(path.cstring)

proc revealItems*(paths: seq[string]) =
  for path in paths: checkPath(path)
  when defined(windows):
    reveal(paths)
  else:
    let items = allocCStringArray(paths)
    defer: deallocCStringArray(items)
    reveal(items, paths.len.cint)

proc writeClipboard*(paths: seq[string], cut = false) =
  ## Export a native file selection for Finder or Explorer.
  if paths.len == 0:
    return
  for path in paths:
    discard path.checkItem()
  when defined(windows):
    copyFiles(paths, cut)
  else:
    if cut: raise newException(IOError, "Use Move Here to move files.")
    let items = allocCStringArray(paths)
    defer: deallocCStringArray(items)
    check pasteboardWrite(items, paths.len.cint)

proc readClipboard*(cutSequence: ptr uint32 = nil): seq[string] =
  ## Do not interpret arbitrary clipboard text as file operations.
  when defined(windows):
    result = clipboardFiles(cutSequence)
  else:
    proc collect(ctx: pointer, path: cstring) {.cdecl.} =
      cast[ptr seq[string]](ctx)[].add($path)
    pasteboardRead(addr result, collect)
