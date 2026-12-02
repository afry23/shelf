// A tiny helper that builds elements: h("button", {class: "btn", onclick}, "text", child).
export function h(tag, attrs = {}, ...children) {
  const element = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs || {})) {
    if (value === null || value === undefined || value === false) continue
    if (name.startsWith("on") && typeof value === "function") element.addEventListener(name.slice(2), value)
    else if (name === "style" && typeof value === "object") Object.assign(element.style, value)
    else if (value === true) element.setAttribute(name, "")
    else element.setAttribute(name, value)
  }
  for (const child of children.flat()) {
    if (child === null || child === undefined || child === false) continue
    element.append(child instanceof Node ? child : document.createTextNode(String(child)))
  }
  return element
}

export function button(label, onclick, attrs = {}) {
  return h("button", {type: "button", class: "btn btn-sm", "aria-label": attrs["aria-label"] || label, onclick, ...attrs}, label)
}

/** An icon of heroicons (the class name must stand in the source whole, so that Tailwind finds it): icon("hero-bookmark"). */
export function icon(name) {
  return h("span", {class: `${name} size-4 shrink-0`, "aria-hidden": "true"})
}

/** A button that shows an icon; `label` is its name for screen readers and its tooltip. */
export function iconButton(name, label, onclick, attrs = {}) {
  return h("button", {type: "button", class: "btn btn-sm btn-square", "aria-label": label, title: label, onclick, ...attrs}, icon(name))
}

/** Swaps the icon of an icon button. */
export function setIcon(buttonElement, name) {
  buttonElement.replaceChildren(icon(name))
}

export const colors = {
  yellow: "#e9c46a",
  green: "#7fb685",
  blue: "#6ea8d9",
  pink: "#e58fb0",
  orange: "#e8955a",
}
