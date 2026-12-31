## Local directory metadata, natural name matching, and navigation history.
import
  std/[algorithm, os, unicode],
  directoryfiles

type
  SortField* = enum
    SortName, SortSize, SortModified, SortKind

  History* = object
    back*, forward*: seq[string]

when defined(windows):
  import winfiles
else:
  {.compile("localfiles.m", "-fobjc-arc").}
  {.passL: "-framework Foundation".}

  type
    EntryCallback = proc(context: pointer, name: cstring, directory: bool,
      size, modified: int64) {.cdecl, gcsafe, raises: [].}

  proc enumerate(path: cstring, showHidden: bool, context: pointer,
      append: EntryCallback): cstring {.importc: "floppyReadDirectory".}
  proc freeError(message: cstring) {.importc: "free", header: "<stdlib.h>".}
  proc nativeCompare(left, right: cstring): cint {.importc: "floppyCompareNames".}
  proc nativeMatches(name, filter: cstring): bool {.importc: "floppyMatches".}

  proc compareNames(left, right: string): int =
    nativeCompare(left.cstring, right.cstring)

  proc matches(name, filter: string): bool =
    nativeMatches(name.cstring, filter.cstring)

  proc addEntry(context: pointer, name: cstring, directory: bool,
      size, modified: int64) {.cdecl, gcsafe, raises: [].} =
    let
      listing = cast[ptr DirectoryListing](context)
      child = $name
    listing.entries.add(DirectoryEntry(
      name: child, path: listing.path / child, directory: directory,
      size: size, modified: modified
    ))

proc readLocalDirectory*(path: string, showHidden: bool): DirectoryListing =
  ## Read one level only, without the remote protocol's entry and byte limits.
  if path.len == 0 or '\0' in path or path.validateUtf8() >= 0:
    raise newException(OSError, "Enter a folder path.")
  when defined(windows):
    result = readWindowsDirectory(path.expandTilde, showHidden)
  else:
    result.path = path.expandTilde().absolutePath().normalizedPath()
    result.parent = result.path.parentDir()
    let error = enumerate(result.path.cstring, showHidden, addr result, addEntry)
    if error != nil:
      let message = $error
      freeError(error)
      raise newException(OSError, message)

proc visibleEntries*(entries: seq[DirectoryEntry], filter: string,
    field: SortField, descending: bool): seq[DirectoryEntry] =
  ## Keep the original listing intact so clearing a search needs no disk access.
  if '\0' in filter or filter.validateUtf8() >= 0:
    return
  for entry in entries:
    if filter.len == 0 or matches(entry.name, filter):
      result.add(entry)
  result.sort(proc(a, b: DirectoryEntry): int =
    if a.directory != b.directory:
      return cmp(b.directory, a.directory)
    case field
    of SortName: discard
    of SortSize: result = cmp(a.size, b.size)
    of SortModified: result = cmp(a.modified, b.modified)
    of SortKind: result = cmp(a.kindLabel(), b.kindLabel())
    if result == 0:
      result = compareNames(a.name, b.name)
    if descending:
      result = -result
  )

proc visit*(history: var History, previous, next: string) =
  ## Commit navigation only after the requested listing arrived successfully.
  if previous.len == 0 or next.len == 0 or previous == next:
    return
  if history.back.len > 0 and history.back[^1] == next:
    discard history.back.pop()
    history.forward.add(previous)
  else:
    if history.forward.len > 0 and history.forward[^1] == next:
      discard history.forward.pop()
    else:
      history.forward.setLen(0)
    history.back.add(previous)
    if history.back.len > 128:
      history.back.delete(0)
