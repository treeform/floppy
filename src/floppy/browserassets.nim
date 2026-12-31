import silky/atlas

proc path(data: string, width = "1.6", ink = "#ECECEC", fill = "none"): string =
  ## Draws a path using the theme's rounded strokes.
  "<path d='" & data & "' stroke='" & ink & "' stroke-width='" & width &
    "' fill='" & fill & "'/>"

proc addBrowserAssets*(sources: AtlasSources) =
  ## Installs the shared navigation controls and file type sprites.
  proc icon(name: string, size: int, artwork: string) =
    ## Keeps logical dimensions stable across fractional raster sizes.
    let svg = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 " &
      $size & " " & $size & "' fill='none' stroke-linecap='round' " &
      "stroke-linejoin='round'>" & artwork & "</svg>"
    sources.addSvg(name, svg)

  for (name, data) in [
    ("back", "M17 10H3M9 4L3 10L9 16"),
    ("up", "M10 17V3M4 9L10 3L16 9"),
    ("go", "M3 10H17M11 4L17 10L11 16"),
    ("right", "M8 6L12 10L8 14"),
    ("down", "M6 8L10 12L14 8"),
    ("tree", "M3 3H17V17H3ZM8 3V17"),
    ("terminal", "M2 3.5H18V16.5H2ZM5.5 7.5L8 10L5.5 12.5M10.5 12.5H14.5"),
    ("grid", "M3 3H8V8H3ZM12 3H17V8H12ZM3 12H8V17H3ZM12 12H17V17H12Z"),
    ("list", "M3 5H4M3 10H4M3 15H4M8 5H17M8 10H17M8 15H17"),
    ("refresh", "M16.5 8A6.75 6.75 0 1 0 16 13M12 8H16.5V3.5")
  ]:
    icon("browser." & name, 20, path(data, "1.7", "#FFFFFF"))
  icon(
    "browser.folder",
    44,
    "<path fill='#5392D4' d='M2 10Q2 6 6 6H16L21 11H38Q42 11 42 15V32" &
    "Q42 38 36 38H8Q2 38 2 32Z'/>" &
    "<rect x='2' y='14' width='40' height='24' rx='4' fill='#83C7FF'/>" &
    "<path d='M3 16Q4 14 6 14H38Q40 14 41 16' stroke='#B9E3FF'/>"
  )

  proc page(name, paper, fold: string, mark = "") =
    ## Gives each file type the same folded page silhouette.
    icon(
      "browser." & name,
      44,
      "<path fill='" & paper & "' d='M6 6Q6 2 10 2H26L38 14V38Q38 42 34 42" &
      "H10Q6 42 6 38Z'/>" &
      "<path fill='" & fold & "' d='M26 2L38 14H30Q26 14 26 10Z'/>" & mark
    )

  page("file", "#DAE0E8", "#9CAABC")
  page(
    "text",
    "#DFE9F4",
    "#A3B5CB",
    path("M14 20H30M14 26H30M14 32H24", "3", "#536E8C")
  )
  page(
    "code",
    "#C9D9FF",
    "#8CA9E5",
    path("M16 21L11 26L16 31M28 21L33 26L28 31M24 19L20 33", "3", "#334F9C")
  )
  page(
    "config",
    "#DFD2F9",
    "#B49CDB",
    path("M13 22H31M13 30H31M18 19V25M26 27V33", "3", "#6C499B")
  )
  page(
    "table",
    "#C5EDDB",
    "#85C7AB",
    path("M13 19H31V33H13ZM13 26H31M20 19V33", "2.5", "#256E56")
  )
  page(
    "image",
    "#BBEAF1",
    "#75C2D1",
    "<circle cx='17' cy='20' r='3.5' fill='#267C90'/>" &
    "<path fill='#267C90' d='M11 33L17 26L21 29L27 20L34 33Z'/>"
  )
  page(
    "audio",
    "#F3C7E6",
    "#D690C2",
    path("M18 30V20L30 17V27", "3", "#943F80") &
    "<circle cx='15' cy='30' r='4.5' fill='#943F80'/>" &
    "<circle cx='27' cy='27' r='4.5' fill='#943F80'/>"
  )
  page(
    "video",
    "#FFC9C5",
    "#EC9793",
    path("M17 18L30 26L17 34Z", "2", "#A94443", "#A94443")
  )
  page(
    "archive",
    "#FADEAA",
    "#DCAA62",
    "<path fill='#955C22' d='M18 2H22V6H18ZM22 6H26V10H22Z" &
    "M18 10H22V14H18ZM22 14H26V18H22ZM18 18H22V22H18Z'/>" &
    path("M18 25H26L27 33H17Z", "3", "#955C22")
  )
