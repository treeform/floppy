## A host supplies a single level of entries. Rendering never opens a path.
import std/[algorithm, os, strutils]

type
  DirectoryEntry* = object
    name*, path*: string
    directory*: bool
    size*: int64
    modified*: int64

  DirectoryListing* = object
    path*, parent*: string
    entries*: seq[DirectoryEntry]
    truncated*: bool

proc sortDirectoryEntries*(entries: var seq[DirectoryEntry]) {.raises: [].} =
  ## Puts folders first and sorts names consistently within each group.
  entries.sort(proc(a, b: DirectoryEntry): int =
    ## Compares the type, then the display name, then exact spelling.
    result = cmp(b.directory, a.directory)
    if result == 0:
      result = cmpIgnoreCase(a.name, b.name)
    if result == 0:
      result = cmp(a.name, b.name)
  )

proc kindLabel*(entry: DirectoryEntry): string =
  if entry.directory:
    return "Folder"
  let suffix = entry.name.splitFile().ext.toLowerAscii()
  case suffix
  of ".app": "Application"
  of "": "File"
  else: suffix[1 .. ^1].toUpperAscii() & " file"
