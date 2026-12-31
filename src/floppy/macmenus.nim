## Native macOS menus and prompts for the standalone file manager.
from windy/common import Button

{.compile("macmenus.m", "-fobjc-arc").}
{.passL: "-framework AppKit".}

type
  LocalCommand* = enum
    NoCommand, NewFolder, NewDocument, OpenSelection, RenameSelection,
    TrashSelection, CopySelection, PasteHere, MoveHere, DuplicateSelection,
    CopyPath, RevealSelection, SelectEverything, PreviewSelection, GoBack,
    GoForward, GoUp, GoHome, GoToFolder, FindFiles, RefreshFolder, ToggleHidden,
    ShowGrid, ShowList, OpenTerminal

  Shortcut = enum
    Command, ShiftCommand, OptionCommand, Plain

  MenuEntry = tuple[
    title: string, key: Button, equivalent: string, shortcut: Shortcut
  ]

const
  Entries: array[LocalCommand, MenuEntry] = [
    ("", ButtonUnknown, "", Plain),
    ("New Folder…", KeyN, "n", ShiftCommand),
    ("New File…", KeyN, "n", Command),
    ("Open", KeyO, "o", Command),
    ("Rename…", KeyEnter, "\r", Plain),
    ("Move to Trash…", KeyBackspace, "\x08", Command),
    ("Copy", KeyC, "c", Command),
    ("Paste", KeyV, "v", Command),
    ("Move Here", KeyV, "v", OptionCommand),
    ("Duplicate", KeyD, "d", Command),
    ("Copy Path", KeyC, "c", OptionCommand),
    ("Show in Finder", KeyR, "r", ShiftCommand),
    ("Select All", KeyA, "a", Command),
    ("Quick Look", KeySpace, " ", Plain),
    ("Back", KeyLeftBracket, "[", Command),
    ("Forward", KeyRightBracket, "]", Command),
    ("Enclosing Folder", KeyUp, "\uF700", Command),
    ("Home", KeyH, "h", ShiftCommand),
    ("Go to Folder…", KeyG, "g", ShiftCommand),
    ("Find in Folder", KeyF, "f", Command),
    ("Refresh", KeyR, "r", Command),
    ("Show Hidden Files", KeyPeriod, ".", ShiftCommand),
    ("as Icons", Key1, "1", Command),
    ("as List", Key2, "2", Command),
    ("Open in Terminal", ButtonUnknown, "", Plain)
  ]

proc startMenu(title: cstring) {.importc: "floppyStartMenu".}
proc addMenuItem(command: cint, title, key: cstring, shortcut: cint)
  {.importc: "floppyAddMenuItem".}
proc updateItem(command, enabled, checked: cint) {.importc: "floppyUpdateItem".}
proc popMenu(): cint {.importc: "floppyPopMenu".}
proc pendingCommand(): cint {.importc: "floppyPendingCommand".}
proc nativePrompt(title, initial: cstring): cstring {.importc: "floppyPrompt".}
proc nativeConfirmTrash(name: cstring, count: cint): cint
  {.importc: "floppyConfirmTrash".}
proc freeAnswer(p: cstring) {.importc: "free", header: "<stdlib.h>".}

proc addItems(commands: openArray[LocalCommand]) =
  for command in commands:
    let item = Entries[command]
    addMenuItem(command.cint, item.title.cstring, item.equivalent.cstring,
      item.shortcut.cint)

proc installMenus*() =
  ## Keep Windy's application menu and append the file manager menus.
  startMenu("File")
  addItems([NewFolder, NewDocument, NoCommand, OpenSelection, PreviewSelection,
    RevealSelection, NoCommand, RenameSelection, DuplicateSelection,
    NoCommand, TrashSelection])
  startMenu("Edit")
  addItems([CopySelection, CopyPath, PasteHere, MoveHere, NoCommand,
    SelectEverything, FindFiles])
  startMenu("View")
  addItems([ShowGrid, ShowList, NoCommand, ToggleHidden, RefreshFolder])
  startMenu("Go")
  addItems([GoBack, GoForward, GoUp, GoHome, NoCommand, GoToFolder, OpenTerminal])

proc updateMenus*(count: int, editing, showHidden, listMode, canBack,
    canForward: bool) =
  for command in NewFolder .. OpenTerminal:
    let
      enabled =
        case command
        of GoToFolder, FindFiles: true
        of GoBack: not editing and canBack
        of GoForward: not editing and canForward
        of RenameSelection: not editing and count == 1
        of OpenSelection, PreviewSelection, RevealSelection, DuplicateSelection,
            TrashSelection, CopySelection, CopyPath: not editing and count > 0
        else: not editing
      checked =
        case command
        of ToggleHidden: showHidden
        of ShowList: listMode
        of ShowGrid: not listMode
        else: false
    updateItem(command.cint, enabled.cint, checked.cint)

proc menuCommand*(): LocalCommand =
  ## Poll outside the draw pass, as menu clicks can arrive without window input.
  LocalCommand(pendingCommand())

proc shortcutCommand*(window: auto, editing: bool): LocalCommand =
  ## Windy handles key-down events before AppKit can match key equivalents.
  let
    cmd = window.buttonDown[KeyLeftSuper] or window.buttonDown[KeyRightSuper]
    shift = window.buttonDown[KeyLeftShift] or window.buttonDown[KeyRightShift]
    alt = window.buttonDown[KeyLeftAlt] or window.buttonDown[KeyRightAlt]
  if window.buttonDown[KeyLeftControl] or window.buttonDown[KeyRightControl] or
      (shift and alt) or ((shift or alt) and not cmd):
    return
  let modifier =
    if not cmd: Plain
    elif shift: ShiftCommand
    elif alt: OptionCommand
    else: Command
  if modifier == Command and window.buttonPressed[KeyL]:
    return GoToFolder
  if not editing:
    if modifier == Command and window.buttonPressed[KeyDown]: return OpenSelection
    if modifier == Command and window.buttonPressed[KeyDelete]: return TrashSelection
    if modifier == Plain and window.buttonPressed[KeyF2]: return RenameSelection
  for command, item in Entries:
    if item.key != ButtonUnknown and item.shortcut == modifier and
        (not editing or command in {GoToFolder, FindFiles}) and
        window.buttonPressed[item.key]:
      return command

proc contextMenu*(count: int): LocalCommand =
  startMenu(nil)
  if count > 0:
    addItems([OpenSelection, PreviewSelection, RevealSelection, NoCommand])
    if count == 1: addItems([RenameSelection])
    addItems([DuplicateSelection, CopySelection, CopyPath, NoCommand,
      TrashSelection])
  else:
    addItems([NewFolder, NewDocument, NoCommand, PasteHere, MoveHere, NoCommand,
      OpenTerminal, RefreshFolder])
  LocalCommand(popMenu())

proc promptName*(title, initial: string): string =
  let value = nativePrompt(title, initial)
  if value != nil:
    result = $value
    freeAnswer(value)

proc confirmTrash*(names: seq[string]): bool =
  names.len > 0 and nativeConfirmTrash(names[0].cstring, names.len.cint) != 0
