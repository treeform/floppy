import
  std/math,
  chroma, silky, vmath, transferprogress

const StatusPadding* = 12

proc drawTransferBar*(sk: Silky, window: auto, progress: TransferProgress, width, y: float32) =
  ## Use a moving segment when the source cannot report a payload length.
  let track = max(0'f, width - 2 * StatusPadding.float32)
  if track <= 0 or progress.label.len == 0: return
  let (left, filled) = progress.barSegment(track)
  rectangle "transfer track":
    box StatusPadding.float32, y, track, 4
    tint rgbx(71, 73, 78, 255)
  if filled > 0:
    rectangle "transfer progress":
      box StatusPadding.float32 + left, y, filled, 4
      tint rgbx(110, 181, 255, 255)
  sk.requestFrame(80)

proc measureStatus*(
  sk: Silky,
  id, text: string,
  width: float32,
  maxLines = 6,
  fontName = "Small",
  padding = StatusPadding
): float32 =
  ## Fits complete status text, with native scrolling beyond the visible lines.
  if text.len == 0:
    textBoxStates.del(id)
    return
  if id notin textBoxStates:
    textBoxStates[id] = TextBoxState(wordWrap: true)
  let
    state = textBoxStates[id]
    font = sk.atlas.fonts[fontName]
    innerWidth = max(1.0'f, width - padding.float32 * 2)
    scale = max(0.001'f, sk.uiScale)
  if not state.sameText(text):
    state.setText(text)
    state.cursor = 0
    state.selector = 0
    state.scrollPos = vec2(0)
  if state.dirty or state.lastMaxWidth != innerWidth or
    state.lineHeight != font.lineHeight:
      state.computeLayout(font, innerWidth)
  let visible = min(
    state.innerHeight,
    max(1, maxLines).float32 * font.lineHeight
  )
  ceil(visible * scale) / scale + padding.float32 * 2

proc drawStatus*(
  sk: Silky,
  window: auto,
  id, text: string,
  width, height: float32,
  color: ColorRGBX,
  fontName = "Small",
  padding = StatusPadding
) =
  ## Keeps the full status selectable and scrollable in a native read-only box.
  if text.len == 0 or width <= 0 or height <= 0:
    return
  let
    savedPadding = sk.theme.padding
    savedColor = sk.theme.disabledTextColor
    savedFont = sk.textStyle
  defer:
    sk.theme.padding = savedPadding
    sk.theme.disabledTextColor = savedColor
    sk.textStyle = savedFont
  sk.theme.padding = padding
  sk.theme.disabledTextColor = color
  sk.textStyle = fontName
  sk.startCurrentChildren()
  var contents = text
  sk.textBox(
    window,
    id,
    contents,
    width,
    height,
    wrapWords = true,
    enabled = false
  )
