## Drag local file URLs from the active Floppy window to other Mac apps.
import std/[os, unicode]

const DragHeader = currentSourcePath().parentDir / "macdrag.h"
{.compile("macdrag.m", "-fobjc-arc").}
{.passL: "-framework AppKit".}

proc beginDrag(paths: cstringArray, count: cint): bool
  {.importc: "floppyStartDrag", header: DragHeader.}
proc dragActive*(): bool {.importc: "floppyDragActive", header: DragHeader.}

proc startDrag*(paths: seq[string]): bool =
  ## Offer the complete selection, or leave a malformed selection untouched.
  if paths.len == 0 or dragActive():
    return false
  for path in paths:
    if not path.isAbsolute or '\0' in path or path.validateUtf8() >= 0:
      return false
  let names = allocCStringArray(paths)
  defer: deallocCStringArray(names)
  beginDrag(names, paths.len.cint)
