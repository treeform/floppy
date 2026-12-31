import
  std/[monotimes, os, sequtils, tempfiles, times],
  ../src/floppy/localjobs

proc runJob(worker: var Worker, job: Job, failure = false, unreadable = false): Reply =
  ## Use the same asynchronous interface as the browser, including its idle state.
  doAssert not worker.busy and not worker.poll(result)
  worker.submit(job)
  doAssert worker.busy
  let deadline = getMonoTime() + initDuration(seconds = 10)
  while not worker.poll(result):
    doAssert getMonoTime() < deadline, "Worker timed out on " & $job.kind
    sleep(1)
  doAssert not worker.busy and not worker.poll(result)
  doAssert result.kind == job.kind
  doAssert (result.error.len > 0) == failure, result.error
  doAssert (result.readError.len > 0) == unreadable, result.readError
  if not unreadable:
    doAssert result.listing.path == job.folder
  if failure:
    doAssert result.focus.len == 0

proc names(reply: Reply): seq[string] =
  reply.listing.entries.mapIt(it.name)

proc testJobs() =
  let
    root = createTempDir("floppy-worker-", "")
    folder = root / "資料"
    original = root / "draft.txt"
    renamed = root / "報告 2.txt"
    copied = folder / renamed.extractFilename
  defer: removeDir(root)
  var worker: Worker
  worker.start()
  defer: worker.close()

  let created = worker.runJob(Job(kind: MakeFolder, folder: root, name: "資料"))
  doAssert created.focus == folder and created.names == @["資料"]
  doAssert created.listing.entries[0].directory
  let document = worker.runJob(Job(kind: MakeDocument, folder: root, name: "draft.txt"))
  doAssert document.focus == original and document.names == @["資料", "draft.txt"]
  writeFile(original, "💾")
  let changed = worker.runJob(Job(kind: Rename, folder: root,
    paths: @[original], name: renamed.extractFilename))
  doAssert changed.focus == renamed and changed.names == @["資料", "報告 2.txt"]
  doAssert not original.fileExists and renamed.readFile == "💾"

  let duplicate = worker.runJob(Job(kind: Copy, folder: folder, paths: @[renamed]))
  doAssert duplicate.names == @["報告 2.txt"]
  doAssert renamed.fileExists and copied.readFile == "💾"

  # A failed mutation still returns the current destination, without overwriting it.
  writeFile(copied, "existing")
  let conflict = worker.runJob(Job(kind: Move, folder: folder, paths: @[renamed]),
    failure = true)
  doAssert conflict.names == duplicate.names
  doAssert renamed.readFile == "💾" and copied.readFile == "existing"
  let collision = worker.runJob(Job(kind: MakeDocument, folder: folder,
    name: copied.extractFilename), failure = true)
  doAssert collision.names == duplicate.names and copied.readFile == "existing"

  writeFile(root / "報告 10.txt", "moved")
  let moved = worker.runJob(Job(kind: Move, folder: folder,
    paths: @[root / "報告 10.txt"]))
  doAssert moved.names == @["報告 2.txt", "報告 10.txt"]
  doAssert not (root / "報告 10.txt").fileExists
  doAssert (folder / "報告 10.txt").readFile == "moved"

  # A missing folder is a read error, distinct from a failed mutation. Reuse
  # the worker for expansion and refresh to ensure no stale reply leaks through.
  let missing = worker.runJob(Job(kind: ReadFolder, folder: root / "gone"),
    unreadable = true)
  doAssert missing.listing.path.len == 0 and missing.names.len == 0
  writeFile(folder / ".hidden", "")
  let branch = worker.runJob(Job(kind: ReadBranch, folder: folder))
  doAssert branch.listing.parent == root and branch.names == moved.names
  let refreshed = worker.runJob(Job(kind: ReadFolder, folder: folder, showHidden: true))
  doAssert ".hidden" in refreshed.names and refreshed.names.len == 3

testJobs()
