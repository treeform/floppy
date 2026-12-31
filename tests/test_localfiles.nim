import
  std/[os, sequtils, tempfiles],
  ../src/floppy/[directoryfiles, localfiles]

when defined(windows):
  import std/winlean, ../src/floppy/winfiles
  proc hide(path: string) =
    doAssert setFileAttributesW(newWideCString(path), FILE_ATTRIBUTE_HIDDEN) != 0
else:
  proc chflags(path: cstring, flags: cuint): cint
      {.importc, header: "<sys/stat.h>".}
  var Hidden {.importc: "UF_HIDDEN", header: "<sys/stat.h>".}: cuint

  proc hide(path: string) =
    doAssert chflags(path.cstring, Hidden) == 0

proc testListing() =
  let root = createTempDir("floppy-local-", "")
  defer: removeDir(root)
  createDir(root / "Folder")
  createDir(root / "Sample.app")
  writeFile(root / "Folder" / "not listed", "")
  writeFile(root / "file 10.txt", "ten")
  writeFile(root / "file 2.txt", "longer")
  writeFile(root / "Café.txt", "utf8")
  writeFile(root / ".dot", "")
  writeFile(root / "Hidden", "")
  hide(root / "Hidden")
  createSymlink(root / "Folder", root / "Link")
  defer:
    when defined(windows):
      discard removeDirectoryW(newWideCString(root / "Link"))
  createSymlink(root / "absent", root / "Broken")
  let
    listing = readLocalDirectory(root / "Folder" / "..", false)
    entries = listing.entries
    names = entries.mapIt(it.name)
  doAssert listing.path == root and listing.parent == root.parentDir
  doAssert not listing.truncated and entries.len == 7, $names
  doAssert ".dot" notin names and "Hidden" notin names and "not listed" notin names
  doAssert entries.filterIt(it.directory).len == (when defined(windows): 3 else: 2)
  doAssert entries[names.find("Folder")].directory
  doAssert entries[names.find("Link")].directory
  doAssert entries[names.find("Link")].path == root / "Link"
  doAssert not entries[names.find("Broken")].directory
  when defined(windows):
    doAssert entries[names.find("Sample.app")].directory
    let drive = root[0 .. 1] & "\\"
    doAssert readLocalDirectory(drive, false).parent == ""
    doAssert folderParent(drive / "test") == drive
    doAssert navigationPath(r"D:\some\folder", r"\work") == r"D:\work"
    doAssert navigationPath(r"D:\some\folder", r"C:/work") == r"C:\work"
    doAssert navigationPath(r"\\server\share\child", "/work") == r"\\server\share\work"
    doAssert fullPath(navigationPath(root / "Folder", "..")) == root
    doAssert fullPath(drive[0..1]) == drive
    doAssert fullPath(drive & "..") == drive
    doAssert folderParent(r"\\server\share") == ""
    doAssert folderParent(r"\\server\share\test") == r"\\server\share"
  else:
    doAssert entries[names.find("Sample.app")].kindLabel == "Application"
  doAssert entries[names.find("file 10.txt")].size == 3
  doAssert entries[names.find("file 10.txt")].modified > 0
  let all = readLocalDirectory(root, true).entries.mapIt(it.name)
  doAssert ".dot" in all and "Hidden" in all
  doAssert visibleEntries(entries, "CAFE", SortName, false).len == 1
  doAssert visibleEntries(entries, "file", SortName, false).mapIt(it.name) ==
    @["file 2.txt", "file 10.txt"]
  doAssert visibleEntries(entries, "file", SortSize, false).mapIt(it.name) ==
    @["file 10.txt", "file 2.txt"]
  doAssert visibleEntries(entries, "file", SortName, true).mapIt(it.name) ==
    @["file 10.txt", "file 2.txt"]
  for field in SortField:
    doAssert visibleEntries(entries, "", field, true)[0].directory
  doAssert entries.mapIt(it.name) == names
  for path in ["", root / "absent", root / "file 10.txt", root & "\0stop"]:
    try:
      discard readLocalDirectory(path, false)
      doAssert false, "Expected an error"
    except OSError:
      discard

  let large = root / "Large"
  createDir(large)
  for i in 0 .. 1000:
    writeFile(large / $i, "")
  let full = readLocalDirectory(large, false)
  doAssert not full.truncated and full.entries.len == 1001

proc testSort() =
  let entries = @[
    DirectoryEntry(name: "B.png", modified: 30),
    DirectoryEntry(name: "A.txt", modified: 20),
    DirectoryEntry(name: "C.app", modified: 10)
  ]
  doAssert visibleEntries(entries, "", SortKind, false).mapIt(it.name) ==
    @["C.app", "B.png", "A.txt"]
  doAssert visibleEntries(entries, "", SortModified, true).mapIt(it.name) ==
    @["B.png", "A.txt", "C.app"]
  doAssert visibleEntries(entries, "missing", SortName, false).len == 0

proc testHistory() =
  var history: History
  history.visit("", "/a")
  history.visit("/a", "/a")
  doAssert history.back.len == 0
  history.visit("/a", "/b")
  history.visit("/b", "/c")
  history.visit("/c", "/b")
  doAssert history.back == @["/a"] and history.forward == @["/c"]
  history.visit("/b", "/a")
  doAssert history.back.len == 0 and history.forward == @["/c", "/b"]
  history.visit("/a", "/b")
  doAssert history.back == @["/a"] and history.forward == @["/c"]
  history.visit("/b", "/d")
  doAssert history.back == @["/a", "/b"] and history.forward.len == 0

testListing()
testSort()
testHistory()
