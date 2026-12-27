import "foliate-js/view.js"
import {Overlayer} from "foliate-js/overlayer.js"
import {h, iconButton, setIcon, colors} from "./dom.js"
import {createFrame} from "./frame.js"
import {createProgress} from "./progress.js"
import {createWheelTurns, keyTurn} from "./turning.mjs"

const themes = {
  light: {label: "Light", background: "#fbfaf7", color: "#1a2220", link: "#2f5d50"},
  dark: {label: "Dark", background: "#161a1b", color: "#e3e8e4", link: "#8dc2af"},
  sepia: {label: "Sepia", background: "#f4ecd8", color: "#433422", link: "#6b4a1e"},
}
const sizes = {min: 70, max: 200, step: 10}
const measures = {narrow: {label: "Narrow", pixels: 560}, medium: {label: "Medium", pixels: 720}, wide: {label: "Wide", pixels: 960}, full: {label: "Full", pixels: null}}

/** The reader of an EPUB (foliate-js): pages or a scroll, themes, size, contents, search, highlights and bookmarks. */
export async function openEpub({root, send, leave, url, name, locator, citable, notes, onSelectNote}) {
  let theme = matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light"
  let size = 100
  let flow = "paginated"
  let columns = 2
  let measure = "medium"
  let items = notes
  let here = null
  let lastCfi = ""
  let pending = null
  let view = null
  let destroyed = false
  const drawn = new Map() // locator -> color of the highlight that is drawn

  const frame = createFrame(root, {background: themes[theme].background})
  const progress = createProgress((l) => send("progress", {locator: l}), locator || null, {leave})

  // -- toolbar
  const percent = h("span", {role: "status", class: "opacity-70"}, "0%")
  // The page turn buttons stand left and right of the text, where the thumbs reach them.
  const edge = "btn btn-ghost absolute inset-y-0 z-10 h-full min-h-0 w-10 rounded-none p-0 opacity-50 hover:opacity-100 focus-visible:opacity-100 disabled:bg-transparent disabled:opacity-20"
  const prev = iconButton("hero-chevron-left", "Previous page", () => turn(false), {disabled: true, class: `${edge} left-0`})
  const next = iconButton("hero-chevron-right", "Next page", () => turn(true), {disabled: true, class: `${edge} right-0`})
  frame.group(percent)

  const sizeLabel = h("span", {class: "opacity-70"}, "Text 100%")
  const smaller = iconButton("hero-magnifying-glass-minus", "Smaller text", () => setSize(size - sizes.step))
  const larger = iconButton("hero-magnifying-glass-plus", "Larger text", () => setSize(size + sizes.step))
  frame.group(smaller, larger, sizeLabel)

  const themeButtons = Object.entries(themes).map(([key, t]) =>
    h(
      "button",
      {type: "button", class: "btn btn-sm btn-square", "aria-label": `${t.label} theme`, title: `${t.label} theme`, "aria-pressed": String(key === theme), onclick: () => setTheme(key)},
      h("span", {class: "size-4 rounded-full border border-base-content/40", style: {background: t.background}, "aria-hidden": "true"}),
    ),
  )
  frame.group(...themeButtons)

  const search = h("input", {type: "search", class: "input input-bordered input-sm", "aria-label": "Search in this book", placeholder: "Search in this book", disabled: true})
  const searchStatus = h("span", {role: "status", class: "opacity-70"})
  search.addEventListener("keydown", (e) => e.key === "Enter" && runSearch())
  frame.group(search, searchStatus)

  const contentsButton = iconButton("hero-list-bullet", "Contents", () => showContents(), {"aria-expanded": "false", class: "btn btn-sm btn-square hidden"})
  const displayButton = iconButton("hero-adjustments-horizontal", "Display: pages, scroll and text width", () => showDisplay(), {"aria-label": "Display", disabled: true})
  frame.group(contentsButton, displayButton)

  const bookmarkButton = iconButton("hero-bookmark", "Add bookmark", () => here && send("bookmark", {locator: here}), {"aria-pressed": "false", disabled: true})
  frame.group(bookmarkButton)

  const selection = frame.selectionBar({
    citable,
    onHighlight: () => highlight(),
    onCite: () => pending && send("quote", {passage: pending.text, locator: pending.cfi}),
  })
  const message = frame.status()

  // -- the book
  const element = document.createElement("foliate-view")
  element.style.cssText = "position:absolute;inset:0 2.5rem"
  frame.surface.append(prev, element, next)

  function styles() {
    const t = themes[theme]
    return `
      @namespace epub "http://www.idpf.org/2007/ops";
      html { font-size: ${size}% !important; }
      html, body { background: ${t.background} !important; color: ${t.color} !important; }
      a:link, a:visited { color: ${t.link} !important; }
      p, li, blockquote, dd { line-height: 1.6; hanging-punctuation: allow-end last; widows: 2; }
      pre { white-space: pre-wrap !important; }
      aside[epub|type~="endnote"], aside[epub|type~="footnote"], aside[epub|type~="note"], aside[epub|type~="rearnote"] { display: none; }
    `
  }

  function setSize(next) {
    size = Math.min(sizes.max, Math.max(sizes.min, next))
    smaller.disabled = size <= sizes.min
    larger.disabled = size >= sizes.max
    sizeLabel.textContent = `Text ${size}%`
    view?.renderer?.setStyles?.(styles())
  }

  function setTheme(key) {
    theme = key
    themeButtons.forEach((b, i) => b.setAttribute("aria-pressed", String(Object.keys(themes)[i] === key)))
    frame.setBackground(themes[key].background)
    view?.renderer?.setStyles?.(styles())
  }

  function layout() {
    if (!view?.renderer) return
    view.renderer.setAttribute("flow", flow)
    view.renderer.setAttribute("max-column-count", String(columns))
    view.renderer.setAttribute("max-inline-size", `${inlineSize()}px`)
  }

  // Full width: a column as wide as the reader allows for the pages shown side by side.
  function inlineSize() {
    const pixels = measures[measure].pixels
    if (pixels) return pixels
    const width = element.getBoundingClientRect().width || root.clientWidth
    return Math.max(320, Math.floor(width / (flow === "paginated" ? columns : 1)))
  }

  // A panel that opens or a window that changes size changes the room of the book.
  const resized = new ResizeObserver(() => {
    if (measure === "full") layout()
  })
  resized.observe(frame.surface)

  // -- turning pages
  let turning = false
  let queued = null // the one turn asked for while another is on its way

  async function turn(forward) {
    if (turning) {
      queued = forward
      return
    }
    turning = true
    try {
      await turnOnce(forward)
      while (queued !== null && view) {
        const wanted = queued
        queued = null
        await turnOnce(wanted)
      }
    } finally {
      turning = false
      queued = null
    }
  }

  // The paginator ignores a turn while it still settles the last one; a click that came too early is repeated. A
  // scroll reports its place later, so a repeat there would move twice.
  async function turnOnce(forward) {
    const attempts = flow === "scrolled" ? 1 : 4
    for (let attempt = 0; attempt < attempts && view; attempt++) {
      const before = lastCfi
      await (forward ? view.next() : view.prev())
      await new Promise((resolve) => setTimeout(resolve, 150))
      if (lastCfi !== before) return
    }
  }

  const rtl = () => view?.book?.dir === "rtl"

  // The target may be in the frame of a chapter, whose elements are not `instanceof` those of this window.
  function targetKind(target) {
    if (target?.isContentEditable || target?.closest?.("input, textarea, select, audio, video")) return "field"
    return target?.closest?.("button, summary, [role=button]") ? "button" : "text"
  }

  function onKey(event) {
    if (!view || event.defaultPrevented || event.isComposing) return
    const modified = event.shiftKey || event.ctrlKey || event.altKey || event.metaKey
    const wanted = keyTurn({key: event.key, modified, target: targetKind(event.target), flow, rtl: rtl()})
    if (!wanted) return
    event.preventDefault()
    // A key that is held turns page after page, but none after it is let go.
    if (!(turning && event.repeat)) void turn(wanted === "forward")
  }

  const wheelTurns = createWheelTurns()
  function onWheel(event) {
    if (!view || event.ctrlKey || flow === "scrolled") return
    event.preventDefault()
    const {deltaX, deltaY, deltaMode, ctrlKey} = event
    const wanted = wheelTurns({deltaX, deltaY, deltaMode, ctrlKey, time: performance.now(), flow, rtl: rtl()})
    if (wanted && !turning) void turn(wanted === "forward")
  }

  // A button that was clicked with the mouse gives the focus back, so that Space turns the page and does not press it.
  function onClick(event) {
    if (event.detail > 0) event.target.closest?.("button")?.blur()
  }

  document.addEventListener("keydown", onKey)
  frame.surface.addEventListener("wheel", onWheel, {passive: false})
  root.addEventListener("click", onClick)

  // The events of a chapter stay in its frame.
  function watchTurning(doc) {
    doc.addEventListener("keydown", onKey)
    doc.addEventListener("wheel", onWheel, {passive: false})
  }

  function unwatchTurning() {
    document.removeEventListener("keydown", onKey)
    frame.surface.removeEventListener("wheel", onWheel)
    root.removeEventListener("click", onClick)
  }

  // -- panels
  function entries(nodes) {
    return h(
      "ul",
      {class: "grid gap-1"},
      nodes.map((node) =>
        h(
          "li",
          {},
          h("button", {type: "button", class: "block w-full text-left hover:underline", onclick: () => view?.goTo(node.href)}, node.label),
          node.subitems?.length ? h("div", {class: "pl-3"}, entries(node.subitems)) : null,
        ),
      ),
    )
  }

  function showContents() {
    const open = frame.togglePanel("contents", "Contents", entries(element.book?.toc ?? []))
    contentsButton.setAttribute("aria-expanded", String(open))
  }

  function displayContent() {
    const choice = (label, current, set, options) =>
      h(
        "div",
        {class: "mb-3"},
        h("h4", {class: "mb-1 font-medium"}, label),
        h(
          "div",
          {role: "group", "aria-label": label, class: "flex flex-wrap gap-1"},
          options.map(([value, text, disabled]) =>
            h(
              "button",
              {
                type: "button",
                class: "btn btn-sm",
                disabled,
                "aria-pressed": String(current === value),
                onclick: () => {
                  set(value)
                  layout()
                  frame.showPanel("display", "Display", displayContent())
                },
              },
              text,
            ),
          ),
        ),
      )
    return h(
      "div",
      {},
      choice("Reading", flow, (v) => (flow = v), [
        ["paginated", "Paged"],
        ["scrolled", "Scrolled"],
      ]),
      choice(
        "Pages",
        columns,
        (v) => (columns = v),
        [
          [1, "One page"],
          [2, "Two pages"],
        ].map(([v, t]) => [v, t, flow === "scrolled"]),
      ),
      choice(
        "Text width",
        measure,
        (v) => (measure = v),
        Object.entries(measures).map(([k, m]) => [k, m.label]),
      ),
    )
  }

  function showDisplay() {
    frame.togglePanel("display", "Display", displayContent())
  }

  async function runSearch() {
    const text = search.value.trim()
    if (!view || !text) return
    searchStatus.textContent = "Searching…"
    const results = h("div", {})
    let hits = 0
    frame.togglePanel("search", "Search results", results)
    try {
      for await (const result of view.search({query: text})) {
        if (result === "done" || !result.subitems) continue
        results.append(
          h("h4", {class: "mt-2 font-medium"}, result.label),
          h(
            "ul",
            {class: "grid gap-1"},
            result.subitems.map((hit) => {
              hits++
              return h(
                "li",
                {},
                h("button", {type: "button", class: "text-left hover:underline", onclick: () => view.goTo(hit.cfi)}, hit.excerpt.pre, h("mark", {}, hit.excerpt.match), hit.excerpt.post),
              )
            }),
          ),
        )
      }
    } finally {
      searchStatus.textContent = hits ? (hits === 1 ? "1 match" : `${hits} matches`) : `Nothing found for ${text}`
    }
  }

  // -- highlights
  async function sectionOf(cfi) {
    try {
      return (await Promise.resolve(view?.resolveCFI(cfi)))?.index ?? null
    } catch {
      return null
    }
  }

  async function drawSection(index) {
    for (const a of items) {
      if (a.kind === "highlight" && a.locator && (await sectionOf(a.locator)) === index) {
        void view?.addAnnotation({value: a.locator, color: a.color})
      }
    }
  }

  function watchSelection(doc, index) {
    doc.addEventListener("selectionchange", () => {
      const sel = doc.getSelection()
      if (!sel || sel.isCollapsed || sel.rangeCount === 0 || !view) {
        if (pending?.doc === doc) {
          pending = null
          selection.setActive(false)
        }
        return
      }
      const range = sel.getRangeAt(0)
      const text = sel.toString().trim().slice(0, 20_000)
      if (!text) return
      const start = range.startContainer
      const end = range.endContainer
      const prefix = start.nodeType === Node.TEXT_NODE ? (start.textContent ?? "").slice(Math.max(0, range.startOffset - 40), range.startOffset) : ""
      const suffix = end.nodeType === Node.TEXT_NODE ? (end.textContent ?? "").slice(range.endOffset, range.endOffset + 40) : ""
      pending = {doc, cfi: view.getCFI(index, range), text, prefix: prefix || undefined, suffix: suffix || undefined}
      selection.setActive(true)
    })
  }

  function highlight() {
    const marked = pending
    if (!marked || !view) return
    pending = null
    selection.setActive(false)
    marked.doc.getSelection()?.removeAllRanges()
    send("annotate", {
      kind: "highlight",
      locator: marked.cfi,
      quote: {exact: marked.text, prefix: marked.prefix ?? "", suffix: marked.suffix ?? ""},
      color: selection.color(),
    })
  }

  // The list of the server is the truth: what is new is drawn, what is gone or has another color is redrawn or removed.
  function sync() {
    if (!view) return
    const wanted = new Map(items.filter((a) => a.kind === "highlight" && a.locator).map((a) => [a.locator, a.color]))
    for (const [locator] of drawn) {
      if (!wanted.has(locator)) {
        void view.deleteAnnotation({value: locator})
        drawn.delete(locator)
      }
    }
    for (const [locator, color] of wanted) {
      if (drawn.get(locator) !== color) void view.addAnnotation({value: locator, color})
    }
    const bookmarked = items.some((a) => a.kind === "bookmark" && a.locator === here)
    bookmarkButton.setAttribute("aria-pressed", String(bookmarked))
    bookmarkButton.setAttribute("aria-label", bookmarked ? "Remove bookmark" : "Add bookmark")
    bookmarkButton.title = bookmarkButton.getAttribute("aria-label")
    setIcon(bookmarkButton, bookmarked ? "hero-bookmark-solid" : "hero-bookmark")
    bookmarkButton.disabled = !here
  }

  // -- open
  try {
    const response = await fetch(url, {credentials: "same-origin"})
    if (!response.ok) throw new Error(`the server answered ${response.status}`)
    const blob = await response.blob()
    await element.open(new File([blob], name, {type: "application/epub+zip"}))
    if (destroyed) {
      resized.disconnect()
      unwatchTurning()
      return {destroy() {}, setAnnotations() {}, go() {}, quote() {}}
    }
    view = element
    let wanted
    try {
      wanted = /^#cfi=(.+)$/.exec(decodeURIComponent(location.hash))?.[1]
    } catch {
      wanted = undefined
    }
    const resume = wanted ?? locator
    let first = true
    element.addEventListener("relocate", (event) => {
      const {cfi, fraction} = event.detail
      percent.textContent = `${Math.round(fraction * 100)}%`
      lastCfi = cfi
      here = cfi
      history.replaceState(null, "", `#cfi=${cfi}`)
      // Opening where the file was left, or at its start, is not a move.
      if (first && !wanted) progress.start(cfi)
      else progress.move(cfi)
      first = false
      sync()
    })
    element.addEventListener("load", (event) => {
      watchSelection(event.detail.doc, event.detail.index)
      watchTurning(event.detail.doc)
    })
    element.addEventListener("create-overlay", (event) => void drawSection(event.detail.index))
    element.addEventListener("draw-annotation", (event) => {
      const {draw, annotation} = event.detail
      draw(Overlayer.highlight, {color: colors[annotation.color] ?? colors.yellow})
      drawn.set(annotation.value, annotation.color)
    })
    element.addEventListener("show-annotation", (event) => {
      const found = items.find((a) => a.locator === event.detail.value)
      if (found) onSelectNote?.(found.id)
    })
    element.renderer.setStyles(styles())
    if (element.book.toc?.length) contentsButton.classList.remove("hidden")
    await element.init({lastLocation: resume ?? null, showTextStart: !resume})
    layout()
    for (const control of [prev, next, search, displayButton]) control.disabled = false
  } catch (e) {
    root.append(h("p", {role: "alert", class: "alert alert-error m-2"}, e.message))
  }

  return {
    setAnnotations(list) {
      items = list
      sync()
    },
    go(target) {
      void view?.goTo(target)
    },
    quote(result) {
      message.textContent = result.error ?? "Quote copied"
      message.setAttribute("role", result.error ? "alert" : "status")
      setTimeout(() => (message.textContent = ""), 5000)
    },
    destroy() {
      destroyed = true
      resized.disconnect()
      unwatchTurning()
      progress.close()
      view = null
      element.close?.()
      element.remove()
    },
  }
}
