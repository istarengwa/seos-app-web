import { normalizedFont } from "./studio_typography"

import { normalizeHex, installHexInputs } from "./studio_hex_inputs"
import { installPlacement } from "./studio_editor_placement"
import { installWaveControls } from "./studio_wave_controls"

export { registerWave, waveSelector, isWave } from "./studio_wave_controls"

export function installControls(editor, root) {
  const selected = () => editor.getSelected()
  const refreshColors = installHexInputs(root)
  installPlacement(editor, root)
  const swatch = root.ownerDocument.createElement("canvas")
  swatch.width = swatch.height = 1
  const context = swatch.getContext("2d", { willReadFrequently: true })
  const hex = color => {
    const exact = normalizeHex(color)
    if (exact) return exact
    if (!context) return "#ffffff"
    context.clearRect(0, 0, 1, 1)
    context.fillStyle = "#ffffff"
    context.fillStyle = color || "#ffffff"
    context.fillRect(0, 0, 1, 1)
    const pixel = context.getImageData(0, 0, 1, 1).data
    return pixel[3] === 0 ? "#ffffff" : "#" + Array.from(pixel).slice(0, 3).map(value => value.toString(16).padStart(2, "0")).join("")
  }
  const synchronizeWave = installWaveControls(editor, root, hex, refreshColors)
  const synchronize = component => {
    const computed = component.getEl() && editor.Canvas.getWindow().getComputedStyle(component.getEl())
    root.querySelectorAll("[data-simple-style]").forEach(input => {
      const property = input.dataset.simpleStyle
      const value = computed?.getPropertyValue(property) || component.getStyle()[property] || ""
      if (input.type === "color") input.value = hex(value === "rgba(0, 0, 0, 0)" || value === "transparent" ? "#ffffff" : value)
      else if (input.type === "range") input.value = property === "opacity" ? Math.round((Number.isFinite(parseFloat(value)) ? parseFloat(value) : 1) * 100) : parseFloat(value) || 0
      else if (property === "font-family") input.value = Array.from(input.options).find(option => normalizedFont(option.value) === normalizedFont(component.getStyle()[property]))?.value || ""
      else input.value = value
      const output = input.closest("label")?.querySelector("output")
      if (output) output.textContent = input.value + (property === "opacity" ? " %" : " px")
    })
    root.querySelector("[data-simple-font-size]").value = Math.round(parseFloat(computed?.fontSize) || 18)
    synchronizeWave(component)
    root.querySelectorAll("[data-studio-flip]").forEach(button => button.setAttribute("aria-pressed", String(component.getAttributes()[`data-studio-flip-${button.dataset.studioFlip}`] === "true")))
  }
  editor.on("component:selected", component => {
    synchronize(component)
    queueMicrotask(() => refreshColors(true))
  })
  root.querySelectorAll("[data-simple-style]").forEach(input => input.addEventListener(input.tagName === "SELECT" ? "change" : "input", () => {
    const component = selected()
    if (!component) return
    const property = input.dataset.simpleStyle
    if (!input.value) { component.removeStyle(property); synchronize(component); return }
    const value = input.type === "range" ? property === "opacity" ? String(Number(input.value) / 100) : input.value + "px" : input.value
    const styles = { [property]: value }
    if (property === "color") component.removeAttributes("data-studio-inherited-color")
    if (property === "background-color") {
      styles["--section-bg"] = value
      styles["background-image"] = "none"
    }
    component.addStyle(styles)
    if (property === "font-size") root.querySelector("[data-simple-font-size]").value = parseFloat(value)
    const output = input.closest("label")?.querySelector("output")
    if (output) output.textContent = input.value + (property === "opacity" ? " %" : " px")
  }))
  root.querySelector("[data-simple-font-size]").addEventListener("input", event => {
    const component = selected()
    const input = event.target
    if (!component || !input.value || !input.checkValidity()) return
    component.addStyle({ "font-size": `${Number(input.value)}px` })
    const preset = root.querySelector('[data-simple-style="font-size"]')
    preset.value = Array.from(preset.options).find(option => option.value === `${Number(input.value)}px`)?.value || ""
  })
  root.querySelectorAll("[data-studio-flip]").forEach(button => button.addEventListener("click", () => {
    const component = selected()
    if (!component) return
    const key = `data-studio-flip-${button.dataset.studioFlip}`
    component.addAttributes({ [key]: component.getAttributes()[key] === "true" ? "false" : "true" })
    const attributes = component.getAttributes()
    component.addStyle({ scale: `${attributes["data-studio-flip-x"] === "true" ? -1 : 1} ${attributes["data-studio-flip-y"] === "true" ? -1 : 1}` })
    synchronize(component)
  }))
  return synchronize
}
