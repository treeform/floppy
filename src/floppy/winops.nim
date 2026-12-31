## Win32 operations on literal paths. No transfer uses a shell command or
## permits replacing an existing destination.
import std/[os, oserrors, strutils, unicode, winlean]
import browserpaths

proc finalPath(handle: Handle, buffer: WideCString, size, flags: int32): int32
  {.stdcall, dynlib: "kernel32", importc: "GetFinalPathNameByHandleW".}

proc resolvedFolder*(path: string): string =
  ## GetFullPathName alone does not resolve junctions or symlinks. Compare
  ## actual targets before creating anything inside a directory being copied.
  let handle = createFileW(newWideCString(path), 0,
    FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE, nil, OPEN_EXISTING,
    FILE_FLAG_BACKUP_SEMANTICS, 0)
  if handle == INVALID_HANDLE_VALUE: raiseOSError(osLastError(), path)
  defer: discard closeHandle(handle)
  let
    buffer = newWideCString(32768)
    size = finalPath(handle, buffer, 32768, 0)
  if size == 0: raiseOSError(osLastError(), path)
  if size >= 32768: raise newException(IOError, "The path is too long.")
  ($buffer).toLower

proc validatePath*(path: string) =
  if not path.windowsAbsolute or path.find(':', 2) >= 0:
    raise newException(IOError, "Expected an absolute drive or share path.")

proc validateName*(name: string) =
  for c in name:
    if c in {'\0'..'\31', '<', '>', ':', '"', '\\', '|', '?', '*'}:
      raise newException(IOError, "This name contains an invalid Windows character.")
  let stem = strutils.strip(name.split('.', 1)[0], leading = false).toUpperAscii
  if name[^1] in {' ', '.'} or stem in ["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$"] or
      (stem.len >= 4 and stem[0..2] in ["COM", "LPT"] and
      stem[3..^1] in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "¹", "²", "³"]):
    raise newException(IOError, "This name is reserved on Windows.")

proc makeDirectory*(path: string) =
  if createDirectoryW(newWideCString(path)) == 0:
    raiseOSError(osLastError(), path)

proc makeFile*(path: string) =
  let handle = createFileW(newWideCString(path), GENERIC_WRITE, 0, nil,
    CREATE_NEW, FILE_ATTRIBUTE_NORMAL or FILE_FLAG_OPEN_REPARSE_POINT, 0)
  if handle == INVALID_HANDLE_VALUE or closeHandle(handle) == 0:
    raiseOSError(osLastError(), path)

proc transfer*(source, target: string, move: bool) =
  let
    src = newWideCString(source)
    dest = newWideCString(target)
  if move:
    if moveFileW(src, dest) == 0: raiseOSError(osLastError(), target)
    return
  let attrs = getFileAttributesW(src)
  if attrs == -1: raiseOSError(osLastError(), source)
  if (attrs and FILE_ATTRIBUTE_REPARSE_POINT) != 0:
    raise newException(IOError, "Cannot copy a link or reparse point: " & source)
  if (attrs and FILE_ATTRIBUTE_DIRECTORY) != 0:
    makeDirectory(target)
    for _, child in walkDir(source, relative = true, checkDir = true):
      validateName(child)
      transfer(source / child, target / child, false)
  elif copyFileW(src, dest, 1) == 0:
    raiseOSError(osLastError(), target)
