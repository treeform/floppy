## Embedded API. Importing Floppy never starts a window or accesses local files.
import floppy/[browserassets, browsericons, directoryfiles, filebrowserviews,
  foldertrees, transferprogress]
export browserassets, browsericons, directoryfiles, filebrowserviews,
  foldertrees, transferprogress

when isMainModule and not defined(nimdoc):
  when defined(macosx) or defined(windows):
    import floppy/desktop
    runDesktop()
  else:
    echo "The standalone Floppy app requires Windows or macOS."
