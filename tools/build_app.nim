## Run with `nim r -d:release tools/build_app.nim` from the project root.
import std/[os, osproc], pixie

when not (defined(macosx) or defined(windows)):
  {.error: "Build Floppy on Windows or macOS.".}

const
  Root = currentSourcePath().parentDir.parentDir
  Info = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>floppy</string>
  <key>CFBundleIdentifier</key><string>local.treeform.floppy</string>
  <key>CFBundleName</key><string>Floppy</string>
  <key>CFBundleDisplayName</key><string>Floppy</string>
  <key>CFBundleIconFile</key><string>Floppy.icns</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
"""

proc runTool(name: string, args: openArray[string]) =
  let process = startProcess(name, workingDir = Root, args = args,
    options = {poUsePath, poParentStreams})
  defer: process.close()
  let code = process.waitForExit()
  if code != 0:
    quit(name & " exited with code " & $code)

proc buildIcon*(output, resources: string) =
  ## Package all standard and Retina sizes from the same source.
  let
    disk = readImage(Root / "data/floppy.svg")
    artwork = disk.shadow(vec2(0, 17), 0, 40, rgba(12, 13, 29, 65))
    icons = output / "Floppy.iconset"
  artwork.draw(disk)
  createDir(icons)
  createDir(resources)
  for size in [16, 32, 128, 256, 512]:
    for density in [1, 2]:
      let
        pixels = size * density
        suffix = if density == 1: ".png" else: "@2x.png"
        name = "icon_" & $size & "x" & $size & suffix
      artwork.resize(pixels, pixels).writeFile(icons / name)
  runTool("iconutil", ["--convert", "icns", "--output",
    resources / "Floppy.icns", icons])

when defined(windows):
  proc windowsIcon(): string =
    ## ICO can store PNG frames. Build the directory, then append the pixels.
    const sizes = [16, 24, 32, 48, 64, 128, 256]
    let disk = readImage(Root / "data/floppy.svg")
    var pixels: string
    proc littleEndian(n, bytes: int): string =
      for i in 0 ..< bytes: result.add(char((n shr (8 * i)) and 255))
    result = "\0\0\1\0" & littleEndian(sizes.len, 2)
    for size in sizes:
      let
        png = disk.resize(size, size).encodeImage(PngFormat)
        side = char(size and 255)
        offset = 6 + 16 * sizes.len + pixels.len
      result.add($side & side & "\0\0\1\0\32\0")
      result.add(littleEndian(png.len, 4) & littleEndian(offset, 4))
      pixels.add(png)
    result.add(pixels)

when isMainModule and defined(windows):
  let
    output = Root / "bin"
    cache = output / "app_cache"
    icon = cache / "floppy.ico"
    script = cache / "floppy.rc"
    resource = cache / "floppy.res.o"
    executable = output / "floppy.exe"
  createDir(cache)
  writeFile(icon, windowsIcon())
  writeFile(script, "1 ICON \"floppy.ico\"\n")
  runTool("windres", ["-I", cache, "-i", script, "-O", "coff", "-o", resource])
  runTool("nim", ["c", "-d:release", "--app:gui", "--nimcache:" & cache,
    "--passL:" & quoteShell(resource), "-o:" & executable, "src/floppy.nim"])
  copyFile(Root / "LICENSE", output / "LICENSE")
  for notice in walkFiles(Root / "data/OFL-*.txt"):
    copyFile(notice, output / notice.extractFilename)
  echo "Built ", executable
elif isMainModule:
  let
    output = Root / "bin"
    app = output / "Floppy.app"
    contents = app / "Contents"
    executable = contents / "MacOS/floppy"
    resources = contents / "Resources"
  createDir(executable.parentDir)
  runTool("nim", ["c", "-d:release", "--nimcache:" & output / "app_cache",
    "-o:" & executable & ".new", "src/floppy.nim"])
  moveFile(executable & ".new", executable)
  writeFile(contents / "Info.plist", Info)
  buildIcon(output, resources)
  copyFile(Root / "LICENSE", resources / "LICENSE")
  for notice in walkFiles(Root / "data/OFL-*.txt"):
    copyFile(notice, resources / notice.extractFilename())
  runTool("codesign", ["--force", "--sign", "-", app])
  runTool("codesign", ["--verify", "--strict", app])
  echo "Built ", app
