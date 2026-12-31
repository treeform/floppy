import std/[atomics, math, monotimes, strutils]

type
  TransferProgress* = object
    label*: string
    moved*, total*: int64
    indeterminate*: bool

  TransferCounter* = object
    moved*, total*: Atomic[int64]

proc snapshot*(counter: var TransferCounter, label: string): TransferProgress =
  TransferProgress(label: label, moved: counter.moved.load(),
    total: counter.total.load())

proc barSegment*(progress: TransferProgress, width: float32): tuple[x, width: float32] =
  if progress.total > 0 and progress.moved <= progress.total and not progress.indeterminate:
    return (0'f, width * (progress.moved.float64 / progress.total.float64).float32)
  let phase = (getMonoTime().ticks div 1_000_000 mod 1800).float32 / 900
  (width * 0.75'f * (1 - abs(1 - phase)), width / 4)

proc sizeLabel*(bytes: int64): string =
  if bytes < 0: return ""
  if bytes < 1024: return $bytes & " B"
  var size = bytes.float64
  for unit in ["KiB", "MiB", "GiB", "TiB", "PiB", "EiB"]:
    size /= 1024
    if size < 1024 or unit == "EiB":
      return (if size < 10: formatFloat(size, ffDecimal, 1)
              else: $round(size).int) & " " & unit

proc caption*(progress: TransferProgress): string =
  result = progress.label
  if result.len == 0 or progress.indeterminate: return
  if progress.total > 0 and progress.moved <= progress.total:
    result.add(" (" & sizeLabel(progress.moved) & " / " & sizeLabel(progress.total) & ")")
  elif progress.moved > 0:
    result.add(" (" & sizeLabel(progress.moved) & ")")
