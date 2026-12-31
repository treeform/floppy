import std/strutils

proc browserIcon*(name: string, directory: bool): string {.raises: [].} =
  ## Picks an icon from the listing without opening the file on its host.
  if directory:
    return "browser.folder"
  let
    dot = name.rfind('.')
    suffix = name[dot + 1 .. ^1].toLowerAscii()
  if dot < 0:
    case suffix
    of "license", "readme", "changelog", "authors", "notice":
      return "browser.text"
    of "makefile", "dockerfile":
      return "browser.code"
    else:
      return "browser.file"
  case suffix
  of "nim", "nimble", "nims", "c", "cpp", "h", "hpp", "m", "mm", "swift",
    "cs", "go", "rs", "py", "rb", "java", "kt", "lua", "js", "jsx", "ts",
    "tsx", "html", "css", "sql", "sh", "ps1", "bat":
      "browser.code"
  of "cfg", "conf", "ini", "json", "toml", "xml", "yaml", "yml", "lock",
    "gitignore", "gitattributes", "editorconfig", "env":
      "browser.config"
  of "txt", "md", "rst", "log", "rtf", "doc", "docx", "pdf", "odt":
    "browser.text"
  of "csv", "tsv", "xls", "xlsx", "ods":
    "browser.table"
  of "png", "jpg", "jpeg", "gif", "bmp", "webp", "avif", "heic", "svg",
    "tif", "tiff", "ico", "icns":
      "browser.image"
  of "mp3", "wav", "flac", "aac", "m4a", "ogg", "opus":
    "browser.audio"
  of "mp4", "mov", "m4v", "mkv", "avi", "webm", "ogv", "mpeg", "mpg":
    "browser.video"
  of "zip", "7z", "tar", "gz", "tgz", "rar", "xz", "bz2", "zst":
    "browser.archive"
  else:
    "browser.file"
