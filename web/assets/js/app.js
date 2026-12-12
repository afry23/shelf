// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/shelf_web"
import topbar from "../vendor/topbar"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
// The view and the page size that a person chose are kept in the browser; the server asks for them once on mount
// and the page tells the browser to store a new choice.
const Hooks = {
  Prefs: {
    mounted() {
      const read = (key) => {
        try {
          return localStorage.getItem(key)
        } catch (_) {
          return null
        }
      }
      this.pushEvent("prefs", {
        view: read("shelf.view"),
        limit: read("shelf.pageSize"),
        openTags: read("shelf.openTags"),
      })
      this.handleEvent("store", ({key, value}) => {
        try {
          localStorage.setItem(key, value)
        } catch (_) {
          // A convenience only.
        }
      })
    },
  },
}

// A tag picked from the list of known tags is set at once, without Enter. A pick arrives as an input event without
// an inputType (Chrome) or as a replacement (Firefox, Safari); typed text that happens to name a tag is left alone.
Hooks.TagPick = {
  mounted() {
    this.el.addEventListener("input", (event) => {
      const field = event.target
      if (event.inputType && event.inputType !== "insertReplacementText") return
      if (![...(field.list?.options ?? [])].some((option) => option.value === field.value)) return
      this.pushEvent("suggest_tag", {tag: field.value})
      field.value = ""
    })
  },
}

// The reader (foliate-js and pdf.js) is a script of its own, loaded when a book is opened.
let readerScript = null
function loadReader() {
  readerScript ??= new Promise((resolve, reject) => {
    if (window.ShelfReader) return resolve(window.ShelfReader)
    const script = document.createElement("script")
    script.src = "/assets/js/reader.js"
    script.onload = () => resolve(window.ShelfReader)
    script.onerror = () => reject(new Error("The reader could not be loaded."))
    document.head.append(script)
  })
  return readerScript
}

Hooks.Reader = {
  async mounted() {
    try {
      const {open} = await loadReader()
      if (this.gone) return
      this.reader = await open(this, this.el)
    } catch (e) {
      const note = document.createElement("p")
      note.setAttribute("role", "alert")
      note.className = "alert alert-error m-2"
      note.textContent = e.message
      this.el.append(note)
    }
  },
  destroyed() {
    this.gone = true
    this.reader?.destroy()
  },
}

// The keys of the lists: "/" goes to the search field, "j" and "k" move through the books, results and entries
// (elements with data-nav), Enter opens the one that has the focus, Escape leaves a field or an entry.
document.addEventListener("keydown", (event) => {
  if (event.defaultPrevented || event.ctrlKey || event.metaKey || event.altKey) return
  const active = document.activeElement
  const typing = active instanceof HTMLElement && (active.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(active.tagName))
  if (event.key === "Escape") {
    if (typing || active?.closest?.("[data-nav]")) active.blur()
    return
  }
  if (typing) return
  if (event.key === "/") {
    const field = document.querySelector("input[type=search][aria-label=Search]")
    if (field) {
      event.preventDefault()
      field.focus()
      field.select()
    }
  } else if (event.key === "j" || event.key === "k") {
    const items = [...document.querySelectorAll("[data-nav]")].filter((el) => el.offsetParent !== null)
    if (items.length === 0) return
    const at = items.indexOf(active?.closest?.("[data-nav]"))
    const next = event.key === "j" ? Math.min(at + 1, items.length - 1) : Math.max(at - 1, 0)
    items[at === -1 && event.key === "k" ? 0 : next].focus()
    items[at === -1 && event.key === "k" ? 0 : next].scrollIntoView({block: "nearest"})
    event.preventDefault()
  } else if (event.key === "Enter" && active?.matches?.("[data-nav]") && active.tagName !== "A") {
    active.querySelector("a")?.click()
  }
})

const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, ...Hooks},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#a77b22"}, shadowColor: "rgba(0, 0, 0, .15)"})
window.addEventListener("phx:page-loading-start", (_info) => topbar.show(300))
window.addEventListener("phx:page-loading-stop", (_info) => {
  topbar.hide()
  markCurrentPage()
})

// The link of the main navigation that leads to the page in view is marked as the current one; a page of the
// "More" menu marks "More" too.
function markCurrentPage() {
  const nav = document.querySelector('nav[aria-label="Main"]')
  if (!nav) return
  const here = window.location.pathname
  let inMenu = false
  nav.querySelectorAll("a[href]").forEach((a) => {
    const path = new URL(a.href).pathname
    const current = path !== "/" && (here === path || here.startsWith(path + "/"))
    if (current) a.setAttribute("aria-current", "page")
    else a.removeAttribute("aria-current")
    if (current && a.closest(".dropdown-content")) inMenu = true
  })
  nav.querySelector("[data-more]")?.toggleAttribute("data-current", inMenu)
}
markCurrentPage()

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", (e) => (keyDown = e.key))
    window.addEventListener("keyup", (_e) => (keyDown = null))
    window.addEventListener(
      "click",
      (e) => {
        if (keyDown === "c") {
          e.preventDefault()
          e.stopImmediatePropagation()
          reloader.openEditorAtCaller(e.target)
        } else if (keyDown === "d") {
          e.preventDefault()
          e.stopImmediatePropagation()
          reloader.openEditorAtDef(e.target)
        }
      },
      true,
    )

    window.liveReloader = reloader
  })
}
