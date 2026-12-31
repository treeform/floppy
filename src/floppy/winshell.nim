## Windows shell services. The UI thread owns OLE for drag and drop.
import std/[os, strutils, winlean]
import winfiles

{.compile: "winshell.c".}
{.passL: "-lshell32 -lole32 -luuid -luser32".}

proc oleInitialize(reserved: pointer): int32 {.stdcall, dynlib: "ole32", importc: "OleInitialize".}
proc stopShell*() {.stdcall, dynlib: "ole32", importc: "OleUninitialize".}
proc nativeRecycle(path: WideCString): int32 {.importc: "floppyRecycle".}
proc nativeSelection(folder, paths: WideCString, count, drag: cint): int32
  {.importc: "floppySelection".}
proc putFiles(paths: WideCString, cut: cint): cint {.importc: "floppyPutFiles".}
proc getFiles(receive: proc(ctx: pointer, path: WideCString) {.cdecl.}, ctx: pointer): uint32
  {.importc: "floppyGetFiles".}
proc finishCut*(sequence: uint32) {.importc: "floppyFinishCut".}
proc properties(path: WideCString): cint {.importc: "floppyProperties".}

proc startShell*() =
  if oleInitialize(nil) < 0:
    raise newException(IOError, "Could not initialize the Windows shell.")

proc recycle*(path: string) =
  if nativeRecycle(newWideCString(path)) != 0:
    raise newException(IOError, "Could not move to the Recycle Bin: " & path)

proc launch*(path: string) =
  if shellExecuteW(0, nil, newWideCString(path), nil, nil, 1) <= 32:
    raise newException(IOError, "Could not open " & path)

proc openTerminalHere*(path: string) =
  let exe = getEnv("SystemRoot") / "System32" / "WindowsPowerShell" / "v1.0" / "powershell.exe"
  if shellExecuteW(0, nil, newWideCString(exe), newWideCString("-NoLogo"),
      newWideCString(path), 1) <= 32:
    raise newException(IOError, "Could not open PowerShell.")

proc showProperties*(path: string) =
  if properties(newWideCString(path)) == 0:
    raise newException(IOError, "Could not show properties for " & path)

proc copyFiles*(paths: seq[string], cut: bool) =
  if putFiles(newWideCString(paths.join("\0") & '\0'), cut.cint) == 0:
    raise newException(IOError, "Could not copy files to the clipboard.")

proc clipboardFiles*(cutSequence: ptr uint32): seq[string] =
  proc collect(ctx: pointer, path: WideCString) {.cdecl.} =
    cast[ptr seq[string]](ctx)[].add($path)
  let sequence = getFiles(collect, addr result)
  if cutSequence != nil: cutSequence[] = sequence

proc shellSelection(paths: seq[string], drag: bool): bool =
  if paths.len == 0: return false
  let folder = paths[0].folderParent
  for path in paths:
    if path.folderParent != folder or '\0' in path: return false
  nativeSelection(newWideCString(folder), newWideCString(paths.join("\0") & '\0'),
    paths.len.cint, drag.cint) >= 0

proc reveal*(paths: seq[string]) =
  if not shellSelection(paths, false):
    raise newException(IOError, "Could not show the selection in Explorer.")

var dragging: bool

proc dragActive*(): bool = dragging

proc startDrag*(paths: seq[string]): bool =
  if dragging: return false
  dragging = true
  defer: dragging = false
  shellSelection(paths, true)
