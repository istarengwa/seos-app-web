const containerTags = ["div", "section", "article", "aside", "main"]
const textTags = ["h1", "h2", "h3", "h4", "h5", "h6", "p", "span", "strong", "em", "small", "li", "blockquote", "figcaption", "cite"]
const descendants = component => component.components().map(child => [child, ...descendants(child)]).flat()
const markedSection = component => component.getAttributes()["data-studio-block"] || component.getAttributes()["data-studio-custom-section"] || component.getClasses().includes("site-section")

export function sectionFor(component) {
  let fallback
  for (let item = component; item; item = item.parent()) {
    if (markedSection(item)) return item
    if (!fallback && ["section", "article"].includes(item.get("tagName"))) fallback = item
  }
  return fallback
}

export const customSectionHtml = '<section class="studio-custom-section" data-studio-custom-section="true" style="min-height:160px;padding:48px 24px;background-color:var(--cream,#FBFAF4)"></section>'
export const customSectionCanvasCss = '[data-studio-custom-section]:empty{outline:2px dashed #759ba6;outline-offset:-2px}[data-studio-custom-section]:empty::before{content:"Section libre · Ajoutez des éléments avec le bouton Ajouter ou glissez-les ici.";display:block;color:#355a66;background:#f4f9fa;padding:16px;font:500 16px/1.6 sans-serif;pointer-events:none}'

export function registerCustomSection(editor) {
  editor.DomComponents.addType("studio-custom-section", {
    isComponent: element => element.hasAttribute?.("data-studio-custom-section"),
    model: { defaults: { tagName: "section", name: "Section libre", droppable: true } }
  })
}

export function insertionTarget(editor, fullSection = false, content) {
  const page = editor.getWrapper().find("[data-studio-page] .page")[0] || editor.getWrapper().find("[data-studio-page]")[0] || editor.getWrapper()
  if (fullSection) return page
  const selected = editor.getSelected()
  let custom
  for (let item = selected; item; item = item.parent()) {
    if (item.getAttributes()["data-studio-custom-section"]) { custom = item; break }
  }
  if (!custom) return page
  for (let item = selected; item; item = item.parent()) {
    if (containerTags.includes(item.get("tagName")) && !item.getAttributes()["data-studio-dynamic"] && editor.Components.canMove(item, content).result) return item
    if (item === custom) break
  }
  return custom
}

const hex = value => {
  if (/^#[\da-f]{6}$/i.test(value || "")) return value.toLowerCase()
  const values = value?.match(/\d+/g)
  return values?.length >= 3 ? "#" + values.slice(0, 3).map(part => Number(part).toString(16).padStart(2, "0")).join("") : "#ffffff"
}
const luminance = color => color.slice(1).match(/../g).map(part => parseInt(part, 16) / 255).map(value => value <= .04045 ? value / 12.92 : ((value + .055) / 1.055) ** 2.4).reduce((sum, value, index) => sum + value * [.2126, .7152, .0722][index], 0)
const comparableColor = value => {
  if (/^#[\da-f]{3}$/i.test(value || "")) return "#" + value.slice(1).split("").map(part => part + part).join("").toLowerCase()
  return /^(#[\da-f]{6}$|rgba?\()/i.test(value || "") ? hex(value) : value
}
const readableColor = background => {
  const contrast = foreground => {
    const [dark, light] = [luminance(background), luminance(foreground)].sort((a, b) => a - b)
    return (light + .05) / (dark + .05)
  }
  return ["#173947", "#ffffff", "#000000"].find(color => contrast(color) >= 4.5)
}
const colorCache = new Map()
let colorContext
const rgba = value => {
  if (!value || value === "transparent") return [0, 0, 0, 0]
  if (!colorCache.has(value)) {
    if (!colorContext) {
      const canvas = document.createElement("canvas")
      canvas.width = canvas.height = 1
      colorContext = canvas.getContext("2d", { willReadFrequently: true })
    }
    colorContext.clearRect(0, 0, 1, 1)
    colorContext.fillStyle = value
    colorContext.fillRect(0, 0, 1, 1)
    const [red, green, blue, alpha] = colorContext.getImageData(0, 0, 1, 1).data
    colorCache.set(value, [red, green, blue, alpha / 255])
  }
  return colorCache.get(value)
}
const backgroundBehind = (component, section) => {
  const result = [0, 0, 0]
  let opacity = 0
  for (let item = component; item; item = item.parent()) {
    const element = item.getEl()
    const color = element ? element.ownerDocument.defaultView.getComputedStyle(element).backgroundColor : item.getStyle()["background-color"]
    const [red, green, blue, alpha] = rgba(color)
    const weight = alpha * (1 - opacity)
    ;[red, green, blue].forEach((channel, index) => { result[index] += channel * weight })
    opacity += weight
    if (item === section || opacity >= .999) break
  }
  return "#" + result.map((channel, index) => Math.round(channel + [251, 250, 244][index] * (1 - opacity)).toString(16).padStart(2, "0")).join("")
}

function paintText(section, color, automatic = section.getAttributes()["data-studio-section-text-mode"] !== "manual") {
  section.addStyle({ color })
  const baseBackground = backgroundBehind(section, section)
  descendants(section).filter(component => textTags.includes(component.get("tagName"))).forEach(component => {
    for (let item = component; item && item !== section; item = item.parent()) {
      const local = comparableColor(item.getStyle().color)
      const inherited = comparableColor(item.getAttributes()["data-studio-inherited-color"])
      if (item.getAttributes()["data-studio-dynamic"] || ["a", "button"].includes(item.get("tagName")) || item.get("stylable") === false || (local && local !== inherited)) return
    }
    const background = backgroundBehind(component, section)
    const foreground = automatic || background !== baseBackground ? readableColor(background) : color
    component.addStyle({ color: foreground })
    component.addAttributes({ "data-studio-inherited-color": foreground })
  })
}

export function installSectionControls(editor, root) {
  const panel = root.querySelector("[data-section-controls]")
  const background = panel.querySelector('[data-section-color="background"]')
  const text = panel.querySelector('[data-section-color="text"]')
  const palette = panel.querySelector("[data-section-palette]")
  let section
  const synchronize = component => {
    section = sectionFor(component)
    panel.hidden = !section
    root.querySelector("[data-element-colors]").hidden = section === component
    if (!section) return
    const element = section.getEl()
    const computed = element && editor.Canvas.getWindow().getComputedStyle(element)
    const title = element?.querySelector("h1,h2,h3")?.textContent?.replace(/\s+/g, " ").trim()
    panel.querySelector("[data-section-name]").textContent = title ? `Section : ${title}` : "Section contenant cet élément"
    const ownBackground = section.getStyle()["background-color"]
    const surface = section.components().find(item => ["section", "article"].includes(item.get("tagName")))?.getEl()
    const surfaceColor = surface && editor.Canvas.getWindow().getComputedStyle(surface).backgroundColor
    const backgroundColor = computed?.backgroundColor === "rgba(0, 0, 0, 0)" ? surfaceColor || computed?.getPropertyValue("--section-bg") : computed?.backgroundColor
    background.value = hex(/^#[\da-f]{6}$/i.test(ownBackground || "") ? ownBackground : backgroundColor)
    text.value = section.getAttributes()["data-studio-section-text"] || hex(computed?.color)
    palette.value = Array.from(palette.options).find(option => option.value.toLowerCase() === background.value)?.value || ""
  }
  const applyText = (color, manual) => {
    paintText(section, color, !manual)
    section.addAttributes({ "data-studio-section-text": color, "data-studio-section-text-mode": manual ? "manual" : "auto" })
  }
  const applyBackground = color => {
    if (!section) return
    section.addStyle({ "background-color": color, "background-image": "none", "--section-bg": color })
    section.components().filter(component => ["section", "article"].includes(component.get("tagName")) || component.getClasses().some(name => ["hero", "info-hero", "travel-hero", "public-hero"].includes(name))).forEach(surface => surface.addStyle({ "background-color": color, "background-image": "none" }))
    const siblings = section.parent()?.components().filter(item => markedSection(item) || ["section", "article"].includes(item.get("tagName"))) || []
    const index = siblings.indexOf(section)
    if (index >= 0) {
      siblings[index - 1]?.addStyle({ "--next-bg": color })
      siblings[index + 1]?.addStyle({ "--previous-bg": color })
    }
    if (section.getAttributes()["data-studio-section-text-mode"] === "manual") applyText(section.getAttributes()["data-studio-section-text"], true)
    else applyText(readableColor(color), false)
    synchronize(editor.getSelected())
  }
  editor.on("component:selected", component => {
    synchronize(component)
    panel.open = section === component
  })
  background.addEventListener("input", () => applyBackground(background.value))
  palette.addEventListener("change", () => { if (palette.value) applyBackground(palette.value) })
  text.addEventListener("input", () => { if (section) applyText(text.value, true) })
  panel.querySelector("[data-select-section]").addEventListener("click", () => { if (section) editor.select(section) })
  editor.on("component:add", component => {
    requestAnimationFrame(() => {
      const parent = sectionFor(component)
      const color = parent?.getAttributes()["data-studio-section-text"]
      if (color) paintText(parent, color)
    })
  })
}
