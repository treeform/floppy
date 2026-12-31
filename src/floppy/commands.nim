## Actions shared by the desktop toolbar, context menus and keyboard.
type
  LocalCommand* = enum
    NoCommand, NewFolder, NewDocument, OpenSelection, RenameSelection,
    TrashSelection, CopySelection, PasteHere, MoveHere, DuplicateSelection,
    CopyPath, RevealSelection, SelectEverything, PreviewSelection, GoBack,
    GoForward, GoUp, GoHome, GoToFolder, FindFiles, RefreshFolder, ToggleHidden,
    ShowGrid, ShowList, OpenTerminal, CutSelection

  Favorite* = tuple[caption, icon, path: string]

when defined(windows):
  const
    PreviewLabel* = "Properties"
    TrashLabel* = "Move to Recycle Bin"
    TrashStatus* = "Moving to Recycle Bin…"
    SystemBrowser* = "Explorer"
else:
  const
    PreviewLabel* = "Quick Look"
    TrashLabel* = "Move to Trash"
    TrashStatus* = "Moving to Trash…"
    SystemBrowser* = "Finder"
