## Non-recursive notifications for just the current folder.
import std/winlean

proc start(path: WideCString, subtree: int32, flags: int32): Handle
  {.stdcall, dynlib: "kernel32", importc: "FindFirstChangeNotificationW".}
proc advance(handle: Handle): int32
  {.stdcall, dynlib: "kernel32", importc: "FindNextChangeNotification".}
proc stop(handle: Handle): int32
  {.stdcall, dynlib: "kernel32", importc: "FindCloseChangeNotification".}

var watcher = INVALID_HANDLE_VALUE

proc watch*(path: string) =
  if watcher != INVALID_HANDLE_VALUE:
    discard stop(watcher)
    watcher = INVALID_HANDLE_VALUE
  if path.len > 0:
    # File and folder names, attributes, size and last write time.
    watcher = start(newWideCString(path), 0, 0x1f)

proc folderChanged*(): bool =
  if watcher != INVALID_HANDLE_VALUE and waitForSingleObject(watcher, 0) == 0:
    if advance(watcher) == 0: watch("")
    return true
