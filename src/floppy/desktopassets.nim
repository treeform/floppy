import pixie, silky/atlas, browserassets

when defined(windows):
  import std/[os, strutils]

  proc addWindowsFonts(regular, bold: Typeface) =
    ## Use installed fonts for filenames outside Rubik's character set.
    let fonts = getEnv("SystemRoot") / "Fonts"
    for name in ["segoeui.ttf", "seguisym.ttf", "msyh.ttc", "malgun.ttf"]:
      let path = fonts / name
      if not fileExists(path): continue
      try:
        if name.endsWith(".ttc"):
          let faces = readTypefaces(path)
          if faces.len > 0: regular.fallbacks.add(faces[0])
        else:
          regular.fallbacks.add(readTypeface(path))
      except PixieError:
        discard # A missing or unsupported system font must not prevent startup.
    bold.fallbacks = regular.fallbacks

const
  Background* = rgbx(33, 36, 44, 255)
  Ink* = rgbx(242, 244, 250, 255)
  Muted* = rgbx(161, 171, 191, 255)
  Accent* = rgbx(145, 182, 255, 255)
  Edge* = rgbx(59, 64, 76, 255)

proc desktopAssets*(): AtlasSources =
  result = newAtlasSources(1024, 2)
  const
    RegularData = staticRead("../../data/Rubik-Regular.ttf")
    BoldData = staticRead("../../data/Rubik-Bold.ttf")
  let
    regular = parseTtf(RegularData)
    bold = parseTtf(BoldData)
  when defined(windows): addWindowsFonts(regular, bold)
  for (name, size, face) in [
    ("Default", 14, regular), ("Small", 13, regular),
    ("Section", 12, bold), ("Heading", 18, bold)]:
    result.addFont(face, name, size.float32, dynamic = true)
  result.addBrowserAssets()
  for (name, color, radius) in [
    ("frame", "none", 0), ("textbox.disabled", "none", 0),
    ("textbox", "#2E333F", 8), ("tooltip", "#414A5E", 6),
    ("surface.chats", "#191C24", 0), ("sidebar.hover", "#303644", 6),
    ("sidebar.selected", "#374F7A", 6), ("scrollbar.track", "none", 4),
    ("scrollbar", "#626E85", 4)]:
    result.addSvg(name & ".9patch", "<svg viewBox='0 0 32 32'><rect width='32' " &
      "height='32' rx='" & $radius & "' fill='" & color & "'/></svg>")
  for (name, d) in [
    ("home", "M2 9L10 2L18 9M4 8V18H8V12H12V18H16V8"),
    ("desktop", "M2 3H18V14H2ZM10 14V17M6 17H14"),
    ("documents", "M5 2H12L16 6V18H5ZM12 2V6H16M8 10H13M8 14H13"),
    ("downloads", "M10 2V13M5 8L10 13L15 8M3 14V17H17V14"),
    ("pictures", "M2 3H18V17H2ZM3 15L8 10L11 13L14 10L18 14M13 7H14"),
    ("applications", "M6 2L15 18M13 2L4 18M2 13H18"),
    ("drive", "M2 12L4 4H16L18 12V17H2ZM2 12H18M13 14.5H15"),
    ("newFolder", "M8 16H2V4H8L10 6H18V10M14 10V18M10 14H18"),
    ("newFile", "M9 18H4V2H12L16 6V9M12 2V6H16M15 11V18M11.5 14.5H18.5"),
    ("trash", "M2 5H18M7 5V2H13V5M4 5L5 18H15L16 5M8 8V15M12 8V15"),
    ("preview", "M1 10Q10 -3 19 10Q10 23 1 10ZM7 10A3 3 0 1 0 13 10A3 3 0 1 0 7 10"),
    ("find", "M2 8A6 6 0 1 1 14 8A6 6 0 1 1 2 8M12.5 12.5L18 18"),
    ("close", "M5 5L15 15M15 5L5 15"),
    ("ascending", "M6 12L10 8L14 12")
  ]:
    result.addSvg("local." & name, "<svg viewBox='0 0 20 20'><path fill='none' " &
      "stroke='white' stroke-width='1.6' stroke-linecap='round' " &
      "stroke-linejoin='round' d='" & d & "'/></svg>")
