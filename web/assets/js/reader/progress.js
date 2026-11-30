/** The most often that a position is sent to the server (F-RDR-4). */
export const SAVE_INTERVAL_MS = 30_000

/**
 * Remembers where a person is in a file. A move is sent at once if the last send is more than 30 seconds ago, else
 * after the rest of the 30 seconds; the last move is sent when the reader is closed, the tab is hidden or the page is
 * left. `send(locator)` hands the place to the server. `known` is the position that needs no saving: the one the file
 * already has, or the start of a file that was never read.
 */
export function createProgress(send, known, {leave = send, interval = SAVE_INTERVAL_MS} = {}) {
  let saved = known
  let pending = null
  let lastSent = 0
  let timer

  // `leaving`: the page is hidden or closed, and the socket may be gone: the place goes by `leave`.
  function flush(leaving = false) {
    clearTimeout(timer)
    timer = undefined
    if (pending !== null && pending !== saved) {
      saved = pending
      lastSent = Date.now()
      ;(leaving ? leave : send)(pending)
    }
    pending = null
  }

  const onHide = () => {
    if (document.visibilityState === "hidden") flush(true)
  }
  const onLeave = () => flush(true)
  document.addEventListener("visibilitychange", onHide)
  addEventListener("pagehide", onLeave)

  return {
    move(locator) {
      pending = locator
      if (locator === saved) {
        clearTimeout(timer)
        timer = undefined
        return
      }
      const wait = lastSent + interval - Date.now()
      if (wait <= 0) flush()
      else if (timer === undefined) timer = setTimeout(() => flush(), wait)
    },
    start(locator) {
      saved = locator
    },
    close() {
      flush(true)
      document.removeEventListener("visibilitychange", onHide)
      removeEventListener("pagehide", onLeave)
    },
  }
}
