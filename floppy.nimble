version = "0.1.0"
author = "treeform"
description = "A Windows and macOS file manager and embeddable Silky file browser."
license = "MIT"
srcDir = "src"
binDir = "bin"
bin = @["floppy"]
installDirs = @["floppy"]
requires "nim >= 2.2.4", "pixie >= 6.1.0", "silky >= 0.2.0", "windy >= 0.5.0"
requires "bumpy", "chroma", "vmath", "opengl"
