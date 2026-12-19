const SOURCE = "data-studio-video-src"
const QUOTE_PREFIX = "data-studio-testimonial-"

export function registerStudioNativeVideo(editor) {
  // Native files stay native in the canvas. The generic GrapesJS type has
  // separate provider/src state and can turn a local source into an empty player.
  editor.DomComponents.addType("studio-native-video", {
    isComponent: element => element.tagName?.toLowerCase() === "video",
    model: {
      defaults: { tagName: "video", name: "Vidéo", droppable: false, editable: false, resizable: true, traits: [] }
    }
  })
}

export function installStudioMediaControls(editor, root, config) {
  const panel = root.querySelector("[data-studio-media-editor]")
  if (!panel) return

  const genericHelp = root.querySelector("[data-studio-generic-content-help]")
  const genericTraits = root.querySelector("[data-studio-traits]")
  const contentTab = root.querySelector('[data-settings-tab="content"]')
  const dynamicNotice = root.querySelector("[data-dynamic-notice]")
  const testimonialFields = panel.querySelector("[data-studio-testimonial-fields]")
  const videoFields = panel.querySelector("[data-studio-video-fields]")
  const mode = panel.querySelector('[data-testimonial-input="mode"]')
  const image = panel.querySelector('[data-testimonial-input="image"]')
  const video = panel.querySelector("[data-native-video-source]")
  let selected

  config.images.forEach(([label, value]) => image.add(new Option(label, value)))

  const isTestimonials = component => component?.getClasses().includes("testimonial-grid")
  const isVideo = component => component?.get("tagName")?.toLowerCase() === "video"
  function updateToggle() {
    panel.querySelector("[data-studio-testimonial-video-options]").hidden = mode.value !== "video"
    panel.querySelector("[data-studio-testimonial-image-options]").hidden = mode.value === "auto"
  }

  function showSelected(component) {
    selected = isTestimonials(component) || isVideo(component) ? component : null
    panel.hidden = !selected
    genericHelp.hidden = Boolean(selected)
    genericTraits.hidden = Boolean(selected)
    if (!selected) return

    contentTab.disabled = false
    dynamicNotice.hidden = true
    const testimonial = isTestimonials(selected)
    testimonialFields.hidden = !testimonial
    videoFields.hidden = testimonial
    const attributes = selected.getAttributes()
    if (testimonial) {
      panel.querySelectorAll("[data-testimonial-input]").forEach(input => {
        const key = input.dataset.testimonialInput
        const legacyKey = key.startsWith("quote-") ? `example-${key}` : key === "image" || key === "alt" ? `${key}-0` : null
        const legacy = legacyKey ? attributes[`${QUOTE_PREFIX}default-${legacyKey}`] : null
        input.value = attributes[QUOTE_PREFIX + key] || (key === "mode" ? "auto" : key.startsWith("quote-") ? "" : legacy || "")
        if (input.tagName === "TEXTAREA") input.placeholder = legacy || ""
      })
      updateToggle()
    } else {
      video.value = attributes[SOURCE] || attributes.src ||
        selected.find("source[src]")[0]?.getAttributes().src || ""
    }
    contentTab.click()
  }

  editor.on("component:selected", showSelected)
  editor.on("component:deselected", () => {
    if (!editor.getSelected()) showSelected(null)
  })

  panel.querySelectorAll("[data-testimonial-input]").forEach(input => {
    input.addEventListener(input.tagName === "SELECT" ? "change" : "input", () => {
      if (!isTestimonials(selected)) return
      const key = input.dataset.testimonialInput
      selected.addAttributes({ [QUOTE_PREFIX + key]: input.value })
      if (key.startsWith("quote-")) {
        const quote = selected.getEl()?.querySelector(`[data-studio-editorial-quote-index="${key.slice(-1)}"]`)
        if (quote) quote.textContent = input.value || input.placeholder
      }
      updateToggle()
    })
  })

  video.addEventListener("change", () => {
    if (!isVideo(selected)) return
    const source = video.value.trim()
    selected.addAttributes({ [SOURCE]: source, src: source, controls: "", playsinline: "", preload: "metadata" })
    selected.find("source").forEach(element => element.remove())
    selected.getEl()?.load()
  })
}
