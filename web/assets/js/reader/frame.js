import {h, button, colors} from "./dom.js"

/**
 * The frame around a reader: a toolbar above, a panel at the side (contents, display, search results) and the surface
 * that the format draws on. The notes are drawn by the server, next to this element.
 */
export function createFrame(root, {background} = {}) {
  root.replaceChildren()
  const bar = h("div", {role: "toolbar", "aria-label": "Reader", class: "flex flex-wrap items-center gap-2 border-b border-base-300 p-2 text-sm"})
  const panel = h("aside", {class: "hidden w-72 shrink-0 overflow-auto border-r border-base-300 p-3 text-sm"})
  const surface = h("div", {class: "relative min-w-0 flex-1", style: background ? {background} : {}})
  const body = h("div", {class: "flex min-h-0 flex-1"}, panel, surface)
  root.classList.add("flex", "flex-col")
  root.append(bar, body)

  return {
    bar,
    surface,
    group(...items) {
      const group = h("span", {class: "flex items-center gap-1"}, ...items)
      bar.append(group)
      return group
    },
    setBackground(color) {
      surface.style.background = color
    },
    /** Shows a panel with a title and content, or closes it when it is open with the same name. */
    togglePanel(name, title, content) {
      if (!panel.classList.contains("hidden") && panel.dataset.name === name) {
        this.closePanel()
        return false
      }
      this.showPanel(name, title, content)
      return true
    },
    showPanel(name, title, content) {
      panel.dataset.name = name
      panel.setAttribute("aria-label", title)
      panel.replaceChildren(h("h3", {class: "mb-2 font-semibold"}, title), content)
      panel.classList.remove("hidden")
    },
    closePanel() {
      panel.classList.add("hidden")
      delete panel.dataset.name
    },
    panelName: () => (panel.classList.contains("hidden") ? null : panel.dataset.name),
    /** The bar for a selection: highlight, copy as quote, and the marker colors. */
    selectionBar({citable, onHighlight, onCite}) {
      let color = "yellow"
      const highlight = button("Highlight", onHighlight, {"aria-label": "Highlight", disabled: true, class: "btn btn-sm"})
      const cite = button("Quote", onCite, {
        "aria-label": "Copy as quote",
        disabled: true,
        title: citable ? "Copy as quote: the passage with its cite key and place" : "Copy as quote (set a cite key on the book page first)",
      })
      const swatches = Object.entries(colors).map(([name, value]) =>
        h("button", {
          type: "button",
          class: "size-5 rounded-full border border-base-300",
          style: {background: value},
          "aria-label": `Marker ${name}`,
          title: `Marker ${name}`,
          "aria-pressed": String(name === color),
          onclick: () => {
            color = name
            for (const s of swatches) s.setAttribute("aria-pressed", String(s === swatches[Object.keys(colors).indexOf(name)]))
          },
        }),
      )
      this.group(highlight, cite, ...swatches)
      return {
        color: () => color,
        setActive(active) {
          highlight.disabled = !active
          cite.disabled = !active || !citable
        },
      }
    },
    status() {
      const el = h("span", {role: "status", class: "opacity-70"})
      bar.append(el)
      return el
    },
  }
}
