## Windows paths and directory metadata. Use a single FindFirst/FindNext scan
## so listing a cloud folder does not open or hydrate every child.
import std/[os, oserrors, strutils, winlean]
import browserpaths, directoryfiles

proc logicalCompare(a, b: WideCString): int32
  {.stdcall, dynlib: "shlwapi", importc: "StrCmpLogicalW".}
proc findString(locale: WideCString, flags: uint32, source: WideCString,
    sourceLen: int32, value: WideCString, valueLen: int32, found, version,
    reserved: pointer, sort: uint): int32
  {.stdcall, dynlib: "kernel32", importc: "FindNLSStringEx".}

proc compareNames*(a, b: string): int =
  logicalCompare(newWideCString(a), newWideCString(b))

proc matches*(name, filter: string): bool =
  const
    FindFromStart = 0x00400000'u32
    IgnoreCaseAndAccents = 0x00000003'u32
  findString(nil, FindFromStart or IgnoreCaseAndAccents, newWideCString(name),
    -1, newWideCString(filter), -1, nil, nil, nil, 0) >= 0

proc folderParent*(path: string): string =
  ## Nim's parentDir returns "C:" for a child of C:\. That is drive-relative.
  result = path.parentDir
  if result.len == 2 and result[1] == ':':
    result.add('\\')

proc navigationPath*(current, input: string): string =
  ## Root-relative input belongs to the displayed drive/share, even when the
  ## process started on another drive.
  result = input.expandTilde.replace('/', '\\')
  if current.len == 0: return
  if result.startsWith('\\') and not result.startsWith("\\\\"):
    var root = current
    while true:
      let parent = root.folderParent
      if parent.len == 0: break
      root = parent
    result = root / result[1 .. ^1]
  elif not result.isAbsolute:
    result = current & "\\" & result

proc fullPath*(path: string): string =
  ## Resolve ".." at drive and share boundaries with Win32.
  let
    input = if path.len == 2 and path[1] == ':': path & "\\" else: path
    buffer = newWideCString(32768)
  var tail: WideCString
  let length = getFullPathNameW(newWideCString(input), 32768, buffer, tail)
  if length == 0:
    raiseOSError(osLastError(), path)
  if length >= 32768:
    raise newException(OSError, "The path is too long.")
  result = $buffer
  if not result.windowsAbsolute:
    raise newException(OSError, "Enter a drive or network folder path.")
  if result.len > 3 and result.endsWith('\\'):
    result.setLen(result.len - 1)

proc readWindowsDirectory*(path: string, showHidden: bool): DirectoryListing =
  result.path = fullPath(path)
  result.parent = result.path.folderParent
  var data: WIN32_FIND_DATA
  let handle = findFirstFileW(newWideCString(result.path / "*"), data)
  if handle == INVALID_HANDLE_VALUE:
    let error = osLastError()
    if error.int == ERROR_FILE_NOT_FOUND and dirExists(result.path):
      return
    raiseOSError(error, result.path)
  defer: findClose(handle)
  while true:
    let
      name = $cast[WideCString](addr data.cFileName[0])
      hidden = (data.dwFileAttributes and FILE_ATTRIBUTE_HIDDEN) != 0 or
        name.startsWith('.')
      directory = (data.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY) != 0
    if name notin [".", ".."] and (showHidden or not hidden):
      result.entries.add(DirectoryEntry(
        name: name, path: result.path / name, directory: directory,
        size: (if directory: 0'i64 else: rdFileSize(data)),
        modified: rdFileTime(data.ftLastWriteTime) div 10_000_000 - 11_644_473_600'i64
      ))
    if findNextFileW(handle, data) == 0:
      let error = osLastError()
      if error.int != ERROR_NO_MORE_FILES:
        raiseOSError(error, result.path)
      break
