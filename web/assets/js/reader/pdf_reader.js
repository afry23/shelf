import {getDocument, GlobalWorkerOptions} from "pdfjs-dist"
import {EventBus, PDFFindController, PDFLinkService, PDFViewer} from "pdfjs-dist/web/pdf_viewer.mjs"
import {h, iconButton, setIcon, colors} from "./dom.js"
import {createFrame} from "./frame.js"
import {createProgress} from "./progress.js"

const PENDING = 3 // FindState.PENDING of the viewer

/**
 * The reader of a PDF (pdf.js): pages, zoom, search, contents, highlights as areas over the page, bookmarks.
 * A PDF page has no positions in its text that a location could name, so a highlight keeps the page and the areas
 * that were marked, as fractions of the page.
 */
export async function openPdf({root, send, leave, url, locator, citable, notes, onSelectNote}) {
  GlobalWorkerOptions.workerSrc = "/assets/js/pdf.worker.js"

  let items = notes
  let page = 1
  let pages = 0
  let scaleFit = true
  let pending = null
  let opened = false
  let matches = null
  let finding = false

  const frame = createFrame(root)
  const progress = createProgress((l) => send("progress", {locator: l}), locator || "page=1", {leave})

  const container = h("div", {class: "absolute inset-0 overflow-auto bg-base-200"})
  const viewerElement = h("div", {class: "pdfViewer"})
  container.append(viewerElement)
  frame.surface.append(container)

  const eventBus = new EventBus()
  const linkService = new PDFLinkService({eventBus})
  const findController = new PDFFindController({linkService, eventBus})
  const viewer = new PDFViewer({container, viewer: viewerElement, eventBus, linkService, findController})
  linkService.setViewer(viewer)

  const clamp = (n) => Math.min(Math.max(1, n), Math.max(1, pages))

  // -- toolbar
  const prev = iconButton("hero-chevron-left", "Previous page", () => viewer.previousPage(), {disabled: true})
  const next = iconButton("hero-chevron-right", "Next page", () => viewer.nextPage(), {disabled: true})
  const pageInput = h("input", {class: "input input-bordered input-sm w-16", "aria-label": "Page", inputmode: "numeric", disabled: true})
  pageInput.addEventListener("keydown", (e) => {
    if (e.key === "Enter" && pages > 0) {
      const n = Number(pageInput.value)
      if (Number.isFinite(n)) viewer.currentPageNumber = clamp(n)
      pageInput.value = String(viewer.currentPageNumber)
    }
  })
  const pageStatus = h("span", {role: "status", class: "opacity-70"}, "Page 1 of 0")
  frame.group(prev, next, pageInput, pageStatus)

  const scaleLabel = h("span", {class: "opacity-70"}, "Fit width")
  frame.group(
    iconButton("hero-magnifying-glass-minus", "Zoom out", () => viewer.decreaseScale()),
    iconButton("hero-magnifying-glass-plus", "Zoom in", () => viewer.increaseScale()),
    iconButton("hero-arrows-right-left", "Fit width", () => (viewer.currentScaleValue = "page-width")),
    scaleLabel,
  )

  const search = h("input", {type: "search", class: "input input-bordered input-sm", "aria-label": "Search in this book", placeholder: "Search in this book", disabled: true})
  const prevMatch = iconButton("hero-chevron-up", "Previous match", () => find(true, true), {disabled: true})
  const nextMatch = iconButton("hero-chevron-down", "Next match", () => find(true), {disabled: true})
  const searchStatus = h("span", {role: "status", class: "opacity-70"})
  search.addEventListener("keydown", (e) => e.key === "Enter" && find(false))
  frame.group(search, prevMatch, nextMatch, searchStatus)

  const contentsButton = iconButton("hero-list-bullet", "Contents", () => showOutline(), {"aria-expanded": "false", class: "btn btn-sm btn-square hidden"})
  frame.group(contentsButton)

  const bookmarkButton = iconButton("hero-bookmark", "Add bookmark", () => send("bookmark", {locator: `page=${page}`}), {"aria-pressed": "false", disabled: true})
  frame.group(bookmarkButton)

  const selection = frame.selectionBar({
    citable,
    onHighlight: () => highlight(),
    onCite: () => pending && send("quote", {passage: pending.text, locator: `page=${pending.page}`}),
  })
  const message = frame.status()

  // -- events of the viewer
  eventBus.on("pagesinit", () => {
    pages = viewer.pagesCount
    viewer.currentScaleValue = "page-width"
    const wanted = /^#page=(\d+)/.exec(location.hash) ?? /^page=(\d+)$/.exec(locator ?? "")
    viewer.currentPageNumber = clamp(wanted ? Number(wanted[1]) : 1)
    page = viewer.currentPageNumber
    history.replaceState(null, "", `#page=${page}`)
    opened = true
    progress.move(`page=${page}`)
    for (const control of [pageInput, search]) control.disabled = false
    updatePage()
  })
  eventBus.on("pagechanging", (event) => {
    page = event.pageNumber
    history.replaceState(null, "", `#page=${page}`)
    if (opened) progress.move(`page=${page}`)
    updatePage()
  })
  eventBus.on("pagerendered", (event) => drawPage(event.pageNumber))
  eventBus.on("scalechanging", (event) => {
    scaleFit = event.presetValue === "page-width"
    scaleLabel.textContent = scaleFit ? "Fit width" : `Zoom ${Math.round(event.scale * 100)}%`
  })
  const matchesChanged = (event) => {
    matches = event.matchesCount
    if (event.state !== undefined) finding = event.state === PENDING
    prevMatch.disabled = nextMatch.disabled = !matches?.total
    if (matches !== null && !finding) {
      const text = search.value.trim()
      searchStatus.textContent = !matches.total ? `Nothing found for ${text}` : matches.total === 1 ? "1 match" : `${matches.current} of ${matches.total} matches`
    }
  }
  eventBus.on("updatefindmatchescount", matchesChanged)
  eventBus.on("updatefindcontrolstate", matchesChanged)

  function updatePage() {
    prev.disabled = page <= 1
    next.disabled = pages === 0 || page >= pages
    pageInput.value = String(page)
    pageStatus.textContent = `Page ${page} of ${pages}`
    syncBookmark()
  }

  function syncBookmark() {
    const bookmarked = items.some((a) => a.kind === "bookmark" && a.locator === `page=${page}`)
    bookmarkButton.setAttribute("aria-pressed", String(bookmarked))
    bookmarkButton.setAttribute("aria-label", bookmarked ? "Remove bookmark" : "Add bookmark")
    bookmarkButton.title = bookmarkButton.getAttribute("aria-label")
    setIcon(bookmarkButton, bookmarked ? "hero-bookmark-solid" : "hero-bookmark")
    bookmarkButton.disabled = pages === 0
  }

  function find(again, previous = false) {
    const query = search.value.trim()
    if (!query) return
    eventBus.dispatch("find", {source: viewer, type: again ? "again" : "", query, caseSensitive: false, entireWord: false, highlightAll: true, findPrevious: previous, matchDiacritics: false})
  }

  // -- highlights: areas over the page, drawn again after every render of the page
  function drawPage(number) {
    const div = viewer.getPageView(number - 1)?.div
    if (!div) return
    div.querySelectorAll(":scope > .shelf-marks").forEach((el) => el.remove())
    const marks = items.filter((a) => a.kind === "highlight" && a.rects && a.locator === `page=${number}`)
    if (marks.length === 0) return
    const layer = h("div", {class: "shelf-marks", style: {position: "absolute", inset: "0", pointerEvents: "none", mixBlendMode: "multiply", opacity: "0.45"}})
    for (const a of marks) {
      for (const [x, y, w, hgt] of a.rects) {
        layer.append(
          h("div", {
            "data-id": a.id,
            style: {position: "absolute", left: `${x * 100}%`, top: `${y * 100}%`, width: `${w * 100}%`, height: `${hgt * 100}%`, background: colors[a.color ?? "yellow"]},
          }),
        )
      }
    }
    div.append(layer)
  }

  function drawAll() {
    for (let n = 1; n <= pages; n++) drawPage(n)
  }

  const onSelection = () => {
    const sel = getSelection()
    if (!sel || sel.isCollapsed || sel.rangeCount === 0) {
      pending = null
      selection.setActive(false)
      return
    }
    const range = sel.getRangeAt(0)
    const pageElement = (range.startContainer.parentElement ?? range.startContainer).closest?.(".page")
    if (!pageElement || !viewerElement.contains(pageElement)) {
      pending = null
      selection.setActive(false)
      return
    }
    const box = pageElement.getBoundingClientRect()
    const text = sel.toString().replace(/\s+/g, " ").trim().slice(0, 20_000)
    const rects = [...range.getClientRects()]
      // Only what lies on the page where the selection starts, and no boxes that are empty.
      .filter((r) => r.width > 1 && r.height > 1 && r.top >= box.top - 1 && r.bottom <= box.bottom + 1 && r.left >= box.left - 1 && r.right <= box.right + 1)
      .map((r) => [(r.left - box.left) / box.width, (r.top - box.top) / box.height, r.width / box.width, r.height / box.height].map((n) => Math.round(Math.min(Math.max(n, 0), 1) * 10_000) / 10_000))
    const number = Number(pageElement.dataset.pageNumber)
    pending = text && rects.length && number > 0 ? {page: number, text, rects: rects.slice(0, 200)} : null
    selection.setActive(pending !== null)
  }
  document.addEventListener("selectionchange", onSelection)

  function highlight() {
    const marked = pending
    if (!marked) return
    pending = null
    selection.setActive(false)
    getSelection()?.removeAllRanges()
    send("annotate", {kind: "highlight", locator: `page=${marked.page}`, quote: {exact: marked.text}, color: selection.color(), rects: marked.rects})
  }

  // -- the outline
  function entries(nodes) {
    return h(
      "ul",
      {class: "grid gap-1"},
      nodes.map((node) =>
        h(
          "li",
          {},
          h("button", {type: "button", class: "block w-full text-left hover:underline", onclick: () => node.dest && void linkService.goToDestination(node.dest)}, node.title),
          node.items?.length ? h("div", {class: "pl-3"}, entries(node.items)) : null,
        ),
      ),
    )
  }

  let outline = []
  function showOutline() {
    const open = frame.togglePanel("contents", "Contents", entries(outline))
    contentsButton.setAttribute("aria-expanded", String(open))
  }

  // Fit width follows the room that the page has: a panel that opens, a window that changes.
  const resizing = new ResizeObserver(() => {
    if (scaleFit && pages > 0) viewer.currentScaleValue = "page-width"
  })
  resizing.observe(container)

  // The file by its address, with the cookie, in parts. The fonts, character maps, color profiles and decoders are
  // part of the build (/pdfjs/), so reading needs no network.
  const task = getDocument({
    url,
    withCredentials: true,
    standardFontDataUrl: "/pdfjs/standard_fonts/",
    cMapUrl: "/pdfjs/cmaps/",
    cMapPacked: true,
    iccUrl: "/pdfjs/iccs/",
    wasmUrl: "/pdfjs/wasm/",
  })
  task.promise
    .then(async (pdf) => {
      viewer.setDocument(pdf)
      linkService.setDocument(pdf, null)
      const tree = await pdf.getOutline()
      outline = tree ?? []
      if (outline.length) contentsButton.classList.remove("hidden")
    })
    .catch((e) => root.append(h("p", {role: "alert", class: "alert alert-error m-2"}, e.message)))

  return {
    setAnnotations(list) {
      items = list
      drawAll()
      syncBookmark()
    },
    go(target) {
      const wanted = /^page=(\d+)$/.exec(target ?? "")
      if (wanted && pages > 0) viewer.currentPageNumber = clamp(Number(wanted[1]))
    },
    quote(result) {
      message.textContent = result.error ?? "Quote copied"
      message.setAttribute("role", result.error ? "alert" : "status")
      setTimeout(() => (message.textContent = ""), 5000)
    },
    destroy() {
      document.removeEventListener("selectionchange", onSelection)
      progress.close()
      resizing.disconnect()
      void task.destroy()
      viewer.setDocument(null)
    },
  }
}
