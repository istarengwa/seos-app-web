const placements = new Set(["start", "center", "end"])
const prefix = "studio-place-"
const cannotPlace = component => !component?.getEl() || component.get("stylable") === false ||
  ["wrapper", "studio-page", "studio-dynamic", "studio-chrome", "studio-wave", "studio-wave-svg", "studio-logo"].includes(component.get("type"))

const viewportScrollCss = `
html, body { scrollbar-color: #315460 #edf4f6; scrollbar-width: auto; }
::-webkit-scrollbar { width: 16px; height: 16px; }
::-webkit-scrollbar-track { background: #edf4f6; }
::-webkit-scrollbar-thumb { background: #315460; border: 2px solid #edf4f6; border-radius: 12px; }
::-webkit-scrollbar-thumb:hover { background: #183e4c; }
@media (forced-colors: active) { html, body { scrollbar-color: auto; } }
`

export function installPlacement(editor, root) {
  const panel = root.querySelector("[data-studio-placement-panel]")
  const field = root.querySelector("[data-studio-placement]")
  const parentButton = root.querySelector("[data-studio-select-parent]")
  const name = root.querySelector("[data-studio-placement-target]")
  const findParent = component => {
    const parent = component?.parent()
    return !cannotPlace(parent) && parent.get("selectable") !== false ? parent : null
  }
  const synchronize = component => {
    const el = component?.getEl()
    const computed = el && el.ownerDocument.defaultView.getComputedStyle(el)
    panel.hidden = !el
    field.disabled = cannotPlace(component) || ["absolute", "fixed"].includes(computed?.position)
    parentButton.disabled = !findParent(component)
    const active = component?.getClasses().find(item => placements.has(item.slice(prefix.length)) && item.startsWith(prefix))
    field.value = active?.slice(prefix.length) || ""
    name.textContent = root.querySelector("[data-studio-selection-name]").textContent
  }
  editor.on("component:selected", synchronize)
  editor.on("component:deselected", () => synchronize(null))
  parentButton.addEventListener("click", () => {
    const parent = findParent(editor.getSelected())
    if (parent) editor.select(parent)
  })
  field.addEventListener("change", () => {
    const component = editor.getSelected()
    if (cannotPlace(component)) return
    const el = component.getEl()
    const view = el.ownerDocument.defaultView
    const computed = view.getComputedStyle(el)
    if (["absolute", "fixed"].includes(computed.position)) return
    const previous = component.getClasses().filter(item => item.startsWith(prefix))
    // Preserve the rendering mode captured by a previous choice.
    const context = previous.filter(item => !placements.has(item.slice(prefix.length)))
    const parent = el.parentElement && view.getComputedStyle(el.parentElement)
    if (context.length === 0) {
      if (parent?.display.includes("flex") && parent.flexDirection.startsWith("column")) context.push("studio-place-column")
      if (!parent?.display.match(/flex|grid/)) {
        const mode = { inline: "block", "inline-flex": "flex", "inline-grid": "grid", "inline-block": "block" }[computed.display]
        if (mode) context.push(`studio-place-as-${mode}`)
        if (!component.getStyle().width || component.getStyle().width === "auto") context.push("studio-place-fit")
      }
    }
    component.removeClass(previous)
    if (placements.has(field.value)) component.addClass([prefix + field.value, ...context])
    synchronize(component)
  })
  const installCanvasStyle = () => {
    const document = editor.Canvas.getDocument()
    if (!document?.head || document.head.querySelector("[data-studio-scrollbars]")) return
    const style = document.createElement("style")
    style.dataset.studioScrollbars = ""
    style.textContent = viewportScrollCss
    document.head.append(style)
  }
  editor.on("load", installCanvasStyle)
  editor.on("canvas:frame:load:head", installCanvasStyle)
}
