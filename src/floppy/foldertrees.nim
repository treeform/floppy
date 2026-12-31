import
  std/[sequtils, strutils],
  browserpaths, directoryfiles

const MaxFolderListings = 32

type
  DirectoryRow* = object
    name*, path*: string
    depth*: int
    expanded*, loaded*, hasChildren*: bool

  FolderListing = object
    path, parent: string
    children: seq[string]
    expanded: bool

  FolderTree* = object
    rows*: seq[DirectoryRow]
    root: string
    folders: seq[FolderListing]

proc folderPath*(path: string): string {.raises: [].} =
  ## Match Windows separators without changing literal POSIX filenames.
  if '\\' in path and path.windowsAbsolute():
    path.replace('\\', '/')
  else:
    path

proc folderIndex(tree: FolderTree, path: string): int {.raises: [].} =
  ## Find a previously read folder in the bounded cache.
  for index, folder in tree.folders:
    if folder.path == path:
      return index
  -1

proc within(path, root: string): bool {.raises: [].} =
  ## Match a folder or descendant at a complete path boundary.
  path.startsWith(root) and (path.len == root.len or
    root.endsWith('/') or path[root.len] == '/')

proc forget(tree: var FolderTree, path: string) {.raises: [].} =
  ## Discard stale children so a recreated folder starts unloaded.
  tree.folders.keepItIf(not it.path.within(path))

proc trim(tree: var FolderTree, path: string) {.raises: [].} =
  ## Evict the oldest branch outside the new selection, or shorten a deep path.
  if tree.folders.len <= MaxFolderListings:
    return
  for folder in tree.folders:
    if not path.within(folder.path):
      let stale = folder.path
      tree.forget(stale)
      return
  let oldest = tree.folderIndex(tree.root)
  for folder in tree.folders:
    if folder.parent == tree.root:
      tree.root = folder.path
      break
  tree.folders.delete(oldest)

proc appendRows(tree: var FolderTree, path: string, depth: int) {.raises: [].} =
  ## Flatten only expanded listings for the scrolling sidebar.
  let
    index = tree.folderIndex(path)
    loaded = index >= 0
    children = loaded and tree.folders[index].children.len > 0
    expanded = children and tree.folders[index].expanded
    name =
      if loaded and tree.folders[index].parent.len == 0:
        path
      else:
        path[path.rfind('/') + 1 .. ^1]
  tree.rows.add(DirectoryRow(
    path: path,
    name: name,
    depth: depth,
    loaded: loaded,
    expanded: expanded,
    hasChildren: children
  ))
  if expanded:
    for child in tree.folders[index].children:
      tree.appendRows(child, depth + 1)

proc rebuild(tree: var FolderTree) {.raises: [].} =
  ## Recompute visible rows only after a change to the tree.
  tree.rows.setLen(0)
  tree.appendRows(tree.root, 0)

proc visit*(tree: var FolderTree, listing: DirectoryListing) {.raises: [].} =
  ## Reveal one validated listing without fetching any other directories.
  let
    path = folderPath(listing.path)
    parent = folderPath(listing.parent)
  if path.len == 0:
    return
  var folder = FolderListing(path: path, parent: parent, expanded: true)
  for entry in listing.entries:
    if entry.directory:
      folder.children.add(folderPath(entry.path))

  let
    root = tree.folderIndex(tree.root)
    previous = tree.folderIndex(path)
    owner = tree.folderIndex(parent)
  if root >= 0 and tree.folders[root].parent == path and
    tree.root in folder.children:
      tree.root = path
  elif previous >= 0:
    tree.folders.delete(previous)
    var removed: seq[string]
    for nested in tree.folders:
      if nested.parent == path and nested.path notin folder.children:
        removed.add(nested.path)
    for stale in removed:
      tree.forget(stale)
  elif owner < 0 or path notin tree.folders[owner].children:
    tree.folders.setLen(0)
    tree.root = path

  for ancestor in tree.folders.mitems:
    if path.within(ancestor.path):
      ancestor.expanded = true
  tree.folders.add(move(folder))
  tree.trim(path)
  tree.rebuild()

proc setExpanded*(tree: var FolderTree, path: string, expanded: bool)
    {.raises: [].} =
  ## Toggle a cached folder without reloading its children.
  let index = tree.folderIndex(folderPath(path))
  if index >= 0 and tree.folders[index].expanded != expanded:
    tree.folders[index].expanded = expanded
    tree.rebuild()
