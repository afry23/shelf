// What turns a page of the EPUB reader (F-RDR-8). Only rules, no page: the features run this file in Node.js.

const PAGED_KEYS = {" ": "forward", ArrowRight: "forward", ArrowDown: "forward", ArrowLeft: "back", ArrowUp: "back"}
// The height of a line and of a page, for a wheel that does not report pixels (deltaMode 1 and 2).
const UNITS = [1, 16, 800]

const opposite = (turn) => (turn === "forward" ? "back" : "forward")

/**
 * The turn that a key asks for: "forward", "back", or null when the key is not ours. `target` is what has the focus:
 * "field" (a person types), "button" (Space presses it) or "text". `modified`: Shift, Ctrl, Alt or Meta is held.
 */
export function keyTurn({key, modified, target, flow, rtl}) {
  const turn = Object.hasOwn(PAGED_KEYS, key) ? PAGED_KEYS[key] : null
  if (!turn || modified || target === "field") return null
  if (key === " " && target === "button") return null
  // A continuous scroll moves up and down by itself.
  if (flow === "scrolled" && (key === "ArrowUp" || key === "ArrowDown")) return null
  return rtl && (key === "ArrowLeft" || key === "ArrowRight") ? opposite(turn) : turn
}

/**
 * Makes one turn of a gesture of the wheel. A trackpad sends events long after the fingers have left it, so a gesture
 * lasts until no event came for `quiet` milliseconds; it turns once, as soon as it has moved `threshold` pixels.
 */
export function createWheelTurns({threshold = 30, quiet = 150} = {}) {
  let last = -Infinity
  let moved = 0
  let turned = false

  return ({deltaX, deltaY, deltaMode, ctrlKey, time, flow, rtl}) => {
    if (ctrlKey || flow === "scrolled") return null
    if (time - last >= quiet) {
      moved = 0
      turned = false
    }
    last = time
    if (turned) return null
    const sideways = Math.abs(deltaX) > Math.abs(deltaY)
    moved += (sideways ? (rtl ? -deltaX : deltaX) : deltaY) * (UNITS[deltaMode] ?? 1)
    if (Math.abs(moved) < threshold) return null
    turned = true
    return moved > 0 ? "forward" : "back"
  }
}
