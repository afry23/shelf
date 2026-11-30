import {openEpub} from "./epub.js"
import {openPdf} from "./pdf_reader.js"

// The reader that the `Reader` hook of the page starts. `hook` is the hook (pushEvent, handleEvent); `root` the
// element that the server left alone (phx-update="ignore").
async function open(hook, root) {
  const dataset = root.dataset
  const send = (event, payload) => hook.pushEvent(event, payload)
  // When the page is left the socket may be gone: the place goes in a request that survives the page.
  const csrf = document.querySelector("meta[name='csrf-token']")?.getAttribute("content") ?? ""
  const leave = (locator) =>
    fetch(`/files/${encodeURIComponent(dataset.file)}/progress`, {
      method: "POST",
      keepalive: true,
      credentials: "same-origin",
      headers: {"content-type": "application/json", "x-csrf-token": csrf},
      body: JSON.stringify({locator}),
    }).catch(() => {})
  const options = {
    root,
    send,
    leave,
    url: dataset.url,
    name: dataset.name || "book",
    locator: dataset.progress || null,
    citable: dataset.citable === "true",
    notes: JSON.parse(dataset.annotations || "[]"),
    // A click on a highlight leads to its note in the panel.
    onSelectNote(id) {
      const note = document.getElementById(`note-${id}`)
      if (!note) return
      note.scrollIntoView({block: "nearest"})
      note.classList.add("ring")
      setTimeout(() => note.classList.remove("ring"), 2000)
    },
  }
  const reader = dataset.format === "pdf" ? await openPdf(options) : await openEpub(options)

  hook.handleEvent("annotations", ({items}) => reader.setAnnotations(items))
  hook.handleEvent("go", ({locator}) => reader.go(locator))
  hook.handleEvent("quote", async (result) => {
    if (result.text) {
      try {
        await copyText(result.text)
      } catch (e) {
        result = {error: e.message}
      }
    }
    reader.quote(result)
  })
  return reader
}

// The Clipboard API needs a secure context (localhost or HTTPS); over plain HTTP on a LAN address a hidden field serves.
async function copyText(text) {
  if (navigator.clipboard && window.isSecureContext) {
    await navigator.clipboard.writeText(text)
    return
  }
  const field = document.createElement("textarea")
  field.value = text
  field.setAttribute("readonly", "")
  field.style.cssText = "position:fixed;opacity:0"
  document.body.append(field)
  field.select()
  const done = document.execCommand("copy")
  field.remove()
  if (!done) throw new Error("The browser did not allow copying. Select the quote and copy it by hand.")
}

window.ShelfReader = {open}
