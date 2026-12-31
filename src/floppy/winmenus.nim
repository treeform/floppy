## Windows places, context menus, prompts and keyboard shortcuts.
import std/[os, strutils]
from windy/common import Button
import commands
export commands

{.compile: "winmenus.c".}
{.passL: "-lshell32 -lole32 -luuid -luser32".}
proc knownFolder(index: cint, buffer: WideCString): cint {.importc: "floppyKnownFolder".}
proc logicalDrives(): uint32 {.stdcall, dynlib: "kernel32", importc: "GetLogicalDrives".}
proc newMenu(): pointer {.stdcall, dynlib: "user32", importc: "CreatePopupMenu".}
proc add(menu: pointer, flags: uint32, command: uint, title: WideCString): cint
  {.stdcall, dynlib: "user32", importc: "AppendMenuW".}
proc popMenu(menu: pointer): cint {.importc: "floppyPopMenu".}
proc prompt(title, initial, answer: WideCString): cint {.importc: "floppyPrompt".}
proc confirm(message: WideCString): cint {.importc: "floppyConfirm".}

proc windowsPlaces*(): seq[Favorite] =
  result.add(("Home", "home", getHomeDir().normalizedPath))
  let buffer = newWideCString(32768)
  for index, name in ["Desktop", "Documents", "Downloads", "Pictures"]:
    if knownFolder(index.cint, buffer) != 0:
      result.add((name, name.toLowerAscii, $buffer))
  let drives = logicalDrives()
  for i in 0 .. 25:
    if (drives and (1'u32 shl i)) != 0:
      let path = $char(ord('A') + i) & ":\\"
      result.add((path, "drive", path))

proc shortcutCommand*(window: auto, editing: bool): LocalCommand =
  let
    ctrl = window.buttonDown[KeyLeftControl] or window.buttonDown[KeyRightControl]
    shift = window.buttonDown[KeyLeftShift] or window.buttonDown[KeyRightShift]
    alt = window.buttonDown[KeyLeftAlt] or window.buttonDown[KeyRightAlt]
  template pressed(key: Button): bool = window.buttonPressed[key]
  if window.buttonDown[KeyLeftSuper] or window.buttonDown[KeyRightSuper] or
      (ctrl and alt): return # Leave AltGr to text input.
  if not shift:
    if (ctrl and pressed(KeyL)) or (alt and pressed(KeyD)): return GoToFolder
    if ctrl and pressed(KeyF): return FindFiles
  if editing: return
  if pressed(MouseButton4): return GoBack
  if pressed(MouseButton5): return GoForward
  if ctrl and shift:
    if pressed(KeyN): return NewFolder
    if pressed(KeyC): return CopyPath
    if pressed(KeyV): return MoveHere
    if pressed(KeyR): return RevealSelection
    if pressed(KeyH): return GoHome
    if pressed(KeyPeriod): return ToggleHidden
  elif ctrl:
    if pressed(KeyN): return NewDocument
    if pressed(KeyO): return OpenSelection
    if pressed(KeyC): return CopySelection
    if pressed(KeyX): return CutSelection
    if pressed(KeyV): return PasteHere
    if pressed(KeyD): return DuplicateSelection
    if pressed(KeyA): return SelectEverything
    if pressed(KeyH): return ToggleHidden
    if pressed(KeyR): return RefreshFolder
    if pressed(Key1): return ShowGrid
    if pressed(Key2): return ShowList
  elif alt and not shift:
    if pressed(KeyLeft): return GoBack
    if pressed(KeyRight): return GoForward
    if pressed(KeyUp): return GoUp
    if pressed(KeyHome): return GoHome
    if pressed(KeyEnter): return PreviewSelection
  elif not shift:
    if pressed(KeyEnter) or pressed(NumpadEnter): return OpenSelection
    if pressed(KeyF2): return RenameSelection
    if pressed(KeyF5): return RefreshFolder
    if pressed(KeyDelete): return TrashSelection
    if pressed(KeySpace): return PreviewSelection
    if pressed(KeyBackspace): return GoBack

proc contextMenu*(count: int): LocalCommand =
  let menu = newMenu()
  if menu == nil: return
  template item(command: LocalCommand, label: string) =
    discard menu.add(0, command.uint, newWideCString(label))
  template separator() = discard menu.add(0x800, 0, nil)
  if count > 0:
    item(OpenSelection, "Open\tEnter")
    item(RevealSelection, "Show in Explorer\tCtrl+Shift+R")
    separator()
    item(CutSelection, "Cut\tCtrl+X")
    item(CopySelection, "Copy\tCtrl+C")
    item(CopyPath, "Copy as path\tCtrl+Shift+C")
    item(DuplicateSelection, "Duplicate\tCtrl+D")
    if count == 1: item(RenameSelection, "Rename…\tF2")
    item(TrashSelection, "Move to Recycle Bin…\tDel")
    if count == 1:
      separator()
      item(PreviewSelection, "Properties\tAlt+Enter")
  else:
    item(NewFolder, "New folder…\tCtrl+Shift+N")
    item(NewDocument, "New file…\tCtrl+N")
    separator()
    item(PasteHere, "Paste\tCtrl+V")
    item(MoveHere, "Move here\tCtrl+Shift+V")
    separator()
    item(OpenTerminal, "Open in PowerShell")
    item(ToggleHidden, "Toggle hidden files\tCtrl+H")
    item(RefreshFolder, "Refresh\tF5")
  LocalCommand(popMenu(menu))

proc promptName*(title, initial: string): string =
  let answer = newWideCString(256)
  if prompt(newWideCString(title), newWideCString(initial), answer) != 0:
    result = $answer

proc confirmTrash*(names: seq[string]): bool =
  if names.len == 0: return false
  let what = if names.len == 1: "“" & names[0] & "”" else: $names.len & " items"
  confirm(newWideCString("Move " & what & " to the Recycle Bin?")) != 0
