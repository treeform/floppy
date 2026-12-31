## Serialize local I/O off the UI thread. Every mutation reloads its destination
## even after partial failure, and the worker never accesses live widget state.
import directoryfiles, fileops, localfiles

type
  JobKind* = enum
    ReadFolder, ReadBranch, MakeFolder, MakeDocument, Rename, Copy, Move, Trash, Stop
  Job* = object
    kind*: JobKind
    folder*, name*: string
    paths*: seq[string]
    showHidden*: bool
  Reply* = object
    kind*: JobKind
    listing*: DirectoryListing
    focus*, error*, readError*: string
  Worker* = object
    requests: Channel[Job]
    replies: Channel[Reply]
    thread: Thread[ptr Worker]
    busy*: bool

proc perform(job: Job): Reply =
  result.kind = job.kind
  try:
    case job.kind
    of MakeFolder: result.focus = createFolder(job.folder, job.name)
    of MakeDocument: result.focus = createDocument(job.folder, job.name)
    of Rename: result.focus = renameItem(job.paths[0], job.name)
    of Copy, Move: transferItems(job.paths, job.folder, job.kind == Move)
    of Trash: trashItems(job.paths)
    else: discard
  except CatchableError as error:
    result.error = error.msg
  try:
    result.listing = readLocalDirectory(job.folder, job.showHidden)
    result.listing.entries = visibleEntries(result.listing.entries, "", SortName, false)
  except CatchableError as error:
    result.readError = error.msg

proc run(worker: ptr Worker) {.thread.} =
  while true:
    let job = worker.requests.recv()
    if job.kind == Stop: break
    var reply = perform(job)
    worker.replies.send(move(reply))

proc start*(worker: var Worker) =
  worker.requests.open(1)
  worker.replies.open(1)
  createThread(worker.thread, run, addr worker)

proc close*(worker: var Worker) =
  worker.requests.send(Job(kind: Stop))
  joinThread(worker.thread)
  worker.requests.close()
  worker.replies.close()

proc submit*(worker: var Worker, job: sink Job) =
  doAssert not worker.busy
  worker.busy = true
  worker.requests.send(move(job))

proc poll*(worker: var Worker, reply: var Reply): bool =
  if worker.busy:
    var received = worker.replies.tryRecv()
    if received.dataAvailable:
      worker.busy = false
      reply = move(received.msg)
      return true
