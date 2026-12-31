import std/[os, tempfiles]
import ../src/floppy/fileops
when defined(windows): import std/strutils

# Exercise real files only within a fresh fixture, never the user's pasteboard,
# Finder, default applications, or Trash.
let
  root = createTempDir("floppy-ops-", "")
  source = createFolder(root, "source")
  dest = createFolder(root, "dest")
  first = createDocument(source, "日本語 file.txt")
  second = createDocument(source, "second.txt")
  folder = createFolder(source, "archive.2026")
  inside = createDocument(folder, "inside.md")

template rejects(operation: untyped) =
  block:
    var rejected = false
    try:
      operation
    except CatchableError:
      rejected = true
    doAssert rejected, astToStr(operation)

doAssert first.readFile == ""
first.writeFile("first")
second.writeFile("second")
inside.writeFile("preserved")
for invalid in ["", ".", "..", "sub/name", "/absolute", "bad\0name"]:
  rejects: discard createFolder(source, invalid)
  rejects: discard createDocument(source, invalid)
  rejects: discard renameItem(first, invalid)
rejects: discard createFolder(source, folder.extractFilename)
rejects: discard createDocument(source, first.extractFilename)
rejects: discard renameItem(first, second.extractFilename)
doAssert first.readFile == "first" and second.readFile == "second"
doAssert renameItem(first, first.extractFilename) == first
let renamed = renameItem(first, "hello $! ' world.txt")
doAssert not first.fileExists and renamed.readFile == "first"

# Transfer to the current folder creates a uniquely named duplicate. Moving
# within the same folder does nothing. Directory suffixes are not extensions.
transferItems(@[second, folder], source, cut = false)
transferItems(@[second], source, cut = false)
transferItems(@[second, folder], source, cut = true)
doAssert (source / "second copy.txt").readFile == "second"
doAssert (source / "second copy 2.txt").readFile == "second"
doAssert (source / "archive.2026 copy" / "inside.md").readFile == "preserved"
doAssert second.readFile == "second" and inside.readFile == "preserved"

# A late collision must abort the whole batch before moving the first file.
transferItems(@[folder], dest, cut = false)
rejects: transferItems(@[renamed, folder], dest, cut = true)
doAssert renamed.fileExists and inside.fileExists
doAssert not (dest / renamed.extractFilename).fileExists
transferItems(@[renamed, second], dest, cut = true)
doAssert not renamed.fileExists and not second.fileExists
doAssert (dest / renamed.extractFilename).readFile == "first"
doAssert (dest / second.extractFilename).readFile == "second"
doAssert (dest / folder.extractFilename / "inside.md").readFile == "preserved"

let
  nested = createFolder(folder, "nested")
  alias = root / "nested-link"
  broken = source / "broken-link"
createSymlink(nested, alias)
createSymlink(root / "missing", broken)
for target in [folder, nested, alias]:
  rejects: transferItems(@[folder], target, cut = false)
  rejects: transferItems(@[folder], target, cut = true)
doAssert inside.readFile == "preserved"
rejects: discard createDocument(source, broken.extractFilename)
rejects: discard renameItem(folder, broken.extractFilename)
doAssert broken.symlinkExists and not (root / "missing").fileExists
rejects: transferItems(@[inside, root / "missing"], dest, cut = true)
doAssert inside.fileExists
rejects: transferItems(@[folder], inside, cut = false)
rejects: trashItems(@["relative"])
rejects: trashItems(@[root / "missing"])
rejects: writeClipboard(@["relative"])
when defined(windows):
  for invalid in [r"sub\name", r"C:local", "a:b", "name.", "file ", "CON",
      "con.txt", "nuL", "aux", "COM1.txt", "LPT²", "name?", "a|b", "a\nb"]:
    rejects: discard createFolder(source, invalid)
    rejects: discard createDocument(source, invalid)
    rejects: discard renameItem(inside, invalid)
  rejects: writeClipboard(@[r"\incomplete"])
  rejects: writeClipboard(@[r"C:relative"])
  rejects: transferItems(@[alias], dest, cut = false)
  doAssert not (dest / alias.extractFilename).dirExists
  let
    other = createFolder(root, "other")
    upper = createDocument(source, "Report.txt")
    lower = createDocument(other, "report.TXT")
  rejects: transferItems(@[upper, lower], dest, cut = true)
  doAssert upper.fileExists and lower.fileExists
  let updated = renameItem(upper, "REPORT.txt")
  doAssert updated.fileExists
  rejects: transferItems(@[folder], nested.toUpperAscii, cut = false)

echo "File operation tests passed."
