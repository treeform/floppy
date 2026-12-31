## Index-based selection in a visible, ordered listing. Reset or remap after
## changing the list so a command can never target a filtered-out entry.
import std/sets
import directoryfiles

type
  Selection* = object
    indices*: HashSet[int]
    anchor*, cursor*: int
    reveal*: bool
    openRequested*, contextRequested*, dragRequested*: bool
    doubleClick*: bool

proc clear*(selection: var Selection) =
  reset(selection)

proc select*(selection: var Selection, index: int, extend = false, toggle = false) =
  if extend and selection.indices.len > 0:
    if not toggle:
      selection.indices.clear()
    for i in min(selection.anchor, index) .. max(selection.anchor, index):
      selection.indices.incl(i)
  else:
    selection.anchor = index
    if toggle and index in selection.indices:
      selection.indices.excl(index)
    else:
      if not toggle:
        selection.indices.clear()
      selection.indices.incl(index)
  selection.cursor = index

proc moveCursor*(selection: var Selection, delta, count: int, extend: bool) =
  if count == 0: return
  let index =
    if selection.indices.len == 0: (if delta < 0: count - 1 else: 0)
    else: clamp(selection.cursor + delta, 0, count - 1)
  selection.select(index, extend)
  selection.reveal = true

proc paths*(selection: Selection, entries: seq[DirectoryEntry]): seq[string] =
  for i, entry in entries:
    if i in selection.indices:
      result.add(entry.path)
