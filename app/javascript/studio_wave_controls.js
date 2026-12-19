export const waveSelector = ".studio-transition--wave,.site-transition,.hero-organic-cut,.page-hero-organic-cut,.public-hero-wave,.yoga-separator,.hero-wave"
export const isWave = component => ["studio-wave", "studio-wave-svg"].includes(component?.get("type"))

export function registerWave(instance) {
  const model = {
    defaults: { name: "Vague de s�paration", "custom-name": "Vague de s�paration", editable: false, droppable: false },
    init() {
      const protect = child => {
        child.set({ selectable: false, hoverable: false, layerable: false, draggable: false, droppable: false })
        child.components().each(protect)
      }
      this.components().each(protect)
    }
  }
  instance.DomComponents.addType("studio-wave", {
    isComponent: element => element.tagName?.toLowerCase() !== "svg" && element.matches?.(waveSelector), model
  })
  instance.DomComponents.addType("studio-wave-svg", {
    extend: "svg",
    isComponent: element => element.tagName?.toLowerCase() === "svg" && element.matches?.(waveSelector), model
  })
}

function boxFor(svg) {
  const attributes = svg.getAttributes()
  const raw = attributes["data-wave-original-box"] || attributes.viewBox || attributes.viewbox || "0 0 1200 120"
  const box = raw.trim().split(/[ ,]+/).map(Number)
  return box.length === 4 && box.every(Number.isFinite) && box[2] > 0 && box[3] > 0 ? box : [0, 0, 1200, 120]
}

function wavePath(box, roundness, depth, accent = false) {
  const [left, top, width, height] = box
  const x = factor => left + width * factor
  const y = factor => top + height * (accent ? Math.max(.02, factor - .14) : factor)
  return `M${x(0)} ${y(.4)} C${x(roundness / 200)} ${y(depth / 100)} ${x(.4)} ${y(1 - depth / 100)} ${x(.55)} ${y(.45)} S${x(.85)} ${y(.95)} ${x(1)} ${y(.4)} L${x(1)} ${top + height} L${x(0)} ${top + height} Z`
}

export function installWaveControls(editor, root, hex, refreshColors) {
  const selected = () => editor.getSelected()
  const field = name => root.querySelector(`[data-wave-control="${name}"]`)
  const mode = root.querySelector("[data-wave-mode]")
  const direction = root.querySelector("[data-wave-direction]")
  const mainColor = root.querySelector("[data-wave-color]")
  const accentColor = root.querySelector("[data-wave-accent-color]")
  const panel = root.querySelector("[data-wave-controls]")

  const svgFor = (wave, create = true) => {
    let svg = wave.get("tagName") === "svg" ? wave : wave.find("svg")[0]
    if (!svg && create) {
      wave.components('<svg viewBox="0 0 1200 120" preserveAspectRatio="none"><path d="M0 45 Q600 120 1200 45 L1200 120 L0 120 Z" fill="#cdae4f"></path></svg>')
      svg = wave.find("svg")[0]
    }
    return svg
  }
  const main = svg => svg?.find("path").at(-1)
  const accent = svg => svg?.find("path").find(path => path.getAttributes()["data-studio-wave-accent"]) ||
    (svg?.find("path").length > 1 ? svg.find("path")[0] : null)
  const readColor = (path, fallback) => {
    const element = path?.getEl()
    return element ? hex(element.ownerDocument.defaultView.getComputedStyle(element).fill) : fallback
  }

  const synchronize = wave => {
    panel.hidden = !isWave(wave)
    if (!isWave(wave)) return
    const attributes = wave.getAttributes()
    const svg = svgFor(wave, false)
    const second = accent(svg)
    mode.value = attributes["data-wave-mode"] || (second ? "double" : "single")
    accentColor.closest("[data-studio-color-picker]").hidden = mode.value !== "double"
    mainColor.value = readColor(main(svg), "#cdae4f")
    accentColor.value = readColor(second, "#0f7184")
    direction.value = attributes["data-wave-direction"] || "up"
    for (const [key, fallback] of Object.entries({ roundness: 55, depth: 65, angle: 0, height: 100 })) {
      field(key).value = attributes[`data-wave-${key}`] || fallback
      root.querySelector(`[data-wave-output="${key}"]`).textContent = field(key).value + (key === "angle" ? "�" : key === "height" ? " px" : "%")
    }
    refreshColors()
  }
  const addAccent = (svg, waveform) => {
    const foreground = main(svg)
    const parent = foreground?.parent() || svg
    const index = Math.max(0, parent.components().models.indexOf(foreground))
    return parent.append({
      type: "svg-in", tagName: "path", selectable: false, hoverable: false, layerable: false, draggable: false, droppable: false,
      attributes: { "data-studio-wave-accent": "true", d: waveform, fill: accentColor.value },
      style: { fill: accentColor.value, opacity: "1", "fill-opacity": "1" }
    }, { at: index })[0]
  }
  mode.addEventListener("change", () => {
    const wave = selected()
    if (!isWave(wave)) return
    const svg = svgFor(wave)
    const existing = accent(svg)
    if (existing) existing.addAttributes({ "data-studio-wave-accent": "true" })
    else if (mode.value === "double") addAccent(svg, wavePath(boxFor(svg), Number(field("roundness").value), Number(field("depth").value), true))
    wave.addAttributes({ "data-wave-mode": mode.value })
    synchronize(wave)
  })

  root.querySelectorAll("[data-wave-control]").forEach(input => input.addEventListener("input", () => {
    const wave = selected()
    if (!isWave(wave)) return
    const svg = svgFor(wave)
    const box = boxFor(svg)
    const roundness = Number(field("roundness").value), depth = Number(field("depth").value)
    if (["roundness", "depth"].includes(input.dataset.waveControl)) {
      main(svg)?.addAttributes({ d: wavePath(box, roundness, depth) })
      if (mode.value === "double") accent(svg)?.addAttributes({ d: wavePath(box, roundness, depth, true) })
    }
    const attributes = {}
    for (const key of ["roundness", "depth", "angle", "height"]) attributes[`data-wave-${key}`] = field(key).value
    wave.addAttributes(attributes)
    wave.addStyle({ height: field("height").value + "px", "min-height": "0", rotate: field("angle").value + "deg" })
    if (svg !== wave) svg.addStyle({ width: "100%", height: "100%" })
    synchronize(wave)
  }))
  direction.addEventListener("change", event => {
    const wave = selected()
    if (!isWave(wave)) return
    const svg = svgFor(wave)
    const original = boxFor(svg).join(" ")
    const [, , width, height] = boxFor(svg)
    let rotation = svg.components().find(child => child.getAttributes()["data-wave-rotation"])
    if (!rotation) {
      const children = [...svg.components().models]
      rotation = svg.append({ type: "svg-in", tagName: "g", attributes: { "data-wave-rotation": "true" } })[0]
      children.forEach(child => child.move(rotation))
    }
    const value = event.target.value
    const vertical = ["left", "right"].includes(value)
    const transforms = { up: "matrix(1 0 0 1 0 0)", down: `matrix(1 0 0 -1 0 ${height})`, left: `matrix(0 1 -1 0 ${height} 0)`, right: `matrix(0 -1 1 0 0 ${width})` }
    rotation.addAttributes({ transform: transforms[value] })
    svg.addAttributes({ "data-wave-original-box": original, viewBox: vertical ? `0 0 ${height} ${width}` : original })
    if (svg !== wave) svg.addStyle({ width: "100%", height: "100%" })
    wave.addAttributes({ "data-wave-direction": value })
    wave.addStyle({ width: vertical ? "100px" : "100%", height: vertical ? "300px" : field("height").value + "px", "min-height": "0" })
  })

  ;[[mainColor, main], [accentColor, accent]].forEach(([input, layer]) => input.addEventListener("input", () => {
    const wave = selected()
    if (!isWave(wave)) return
    const path = layer(svgFor(wave))
    if (!path) return
    path.addAttributes({ fill: input.value })
    // An explicitly chosen flat color should not still blend with the page below.
    path.addStyle({ fill: input.value, opacity: "1", "fill-opacity": "1" })
  }))
  return synchronize
}
