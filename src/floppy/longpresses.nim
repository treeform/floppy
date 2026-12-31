import vmath

const
  LongPressDelay* = 500'i64
  LongPressSlop* = 6.0'f

type
  LongPressPhase* = enum
    WaitingPress, HeldPress, ReleasedPress, CancelledPress

  LongPress* = object
    origin*: Vec2
    started*: int64
    phase*: LongPressPhase

proc beginLongPress*(point: Vec2, nowMs: int64): LongPress =
  ## Begins a stationary hold measured in logical points and monotonic time.
  LongPress(origin: point, started: nowMs)

proc updateLongPress*(
  press: var LongPress,
  point: Vec2,
  down, released, interrupted: bool,
  nowMs: int64
): LongPressPhase =
  ## Gives early movement to scrolling and activates only a held finger.
  if press.phase != WaitingPress:
    return press.phase
  let delta = point - press.origin
  if interrupted or point.x < 0 or point.y < 0 or nowMs < press.started or
    max(abs(delta.x), abs(delta.y)) >= LongPressSlop:
      press.phase = CancelledPress
  elif released or not down:
    press.phase = if released: ReleasedPress else: CancelledPress
  elif nowMs - press.started >= LongPressDelay:
    press.phase = HeldPress
  press.phase

proc longPressFrameDelay*(press: LongPress, nowMs: int64): int =
  ## Schedules the next frame even when a stationary finger sends no events.
  max(1'i64, LongPressDelay - (nowMs - press.started)).int
