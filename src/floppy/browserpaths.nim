import std/strutils

proc windowsAbsolute*(path: string): bool {.raises: [].} =
  ## Recognizes fully qualified drive and share paths on any client platform.
  if path.len >= 3 and path[0] in {'a' .. 'z', 'A' .. 'Z'} and
    path[1] == ':' and path[2] in {'/', '\\'}:
      return true
  let normalized = path.replace('\\', '/')
  if not normalized.startsWith("//") or
    normalized.startsWith("//?/") or normalized.startsWith("//./"):
      return false
  let fields = normalized[2 .. ^1].split('/')
  fields.len >= 2 and fields[0].len > 0 and fields[1].len > 0 and
    fields[0] notin [".", ".."] and fields[1] notin [".", ".."]
