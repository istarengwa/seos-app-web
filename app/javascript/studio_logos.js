const areas = ["header", "footer"]

export function installSiteLogos(editor, root, config, changed, uploading) {
  let pending = 0
  const settingsFor = area => ({ ...config.logoDefaults[area], ...config.settings.site?.[area] })
  const componentsFor = area => editor.getWrapper().find(`[data-studio-logo="${area}"]`)
  const reveal = area => componentsFor(area)[0]?.getEl()?.scrollIntoView({ block: "center", behavior: "smooth" })
  const apply = area => {
    const settings = settingsFor(area)
    const image = config.logoImages[settings.logo]
    if (!image) return
    const preview = root.querySelector(`[data-site-logo-preview="${area}"]`)
    preview.src = image.url; preview.alt = settings.alt
    root.querySelector(`[data-site-logo="${area}"]`).value = settings.logo
    editor.UndoManager.skip(() => componentsFor(area).forEach(component => component.addAttributes({ src: image.url, alt: settings.alt })))
  }
  const change = (area, values) => {
    config.settings.site ||= {}
    config.settings.site[area] = { ...settingsFor(area), ...values }
    apply(area); changed()
  }
  const updateOptions = () => areas.forEach(area => {
    const select = root.querySelector(`[data-site-logo="${area}"]`)
    select.replaceChildren(...Object.entries(config.logoImages).map(([value, image]) => new Option(image.label, value)))
    select.value = settingsFor(area).logo
  })
  updateOptions()
  areas.forEach(area => {
    const select = root.querySelector(`[data-site-logo="${area}"]`)
    const description = root.querySelector(`[data-site-logo-alt="${area}"]`)
    const fileInput = root.querySelector(`[data-site-logo-upload="${area}"]`)
    const status = root.querySelector(`[data-site-logo-status="${area}"]`)
    select.addEventListener("change", () => { change(area, { logo: select.value }); reveal(area) })
    description.addEventListener("input", () => change(area, { alt: description.value.trim() || config.logoDefaults[area].alt }))
    description.addEventListener("change", () => { description.value = settingsFor(area).alt })
    root.querySelector(`[data-site-logo-reveal="${area}"]`).addEventListener("click", () => reveal(area))
    root.querySelector(`[data-site-logo-reset="${area}"]`).addEventListener("click", () => {
      change(area, config.logoDefaults[area])
      description.value = settingsFor(area).alt
      status.textContent = "Logo SEOS rétabli dans le brouillon."
      status.dataset.state = "saved"
      reveal(area)
    })
    fileInput.addEventListener("change", async () => {
      const file = fileInput.files[0]
      if (!file) return
      status.dataset.state = "loading"
      if (file.size > 5 * 1024 * 1024 || !["image/png", "image/jpeg", "image/webp"].includes(file.type)) {
        status.textContent = "Choisissez un PNG, JPEG ou WebP de 5 Mo maximum."
        status.dataset.state = "error"; fileInput.value = ""; return
      }
      const controls = root.querySelector(`[data-site-logo-card="${area}"]`).querySelectorAll("input,select,button")
      controls.forEach(control => { control.disabled = true })
      pending += 1; uploading(true)
      status.textContent = "Import du logo en cours…"
      try {
        const body = new FormData(); body.append("image", file)
        const response = await fetch(config.logoUploadUrl, { method: "POST", headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content, Accept: "application/json" }, body })
        const result = await response.json().catch(() => ({}))
        if (!response.ok || !result.value || !result.url) throw new Error(result.error || "Impossible d’importer le logo. Rechargez le Studio et réessayez.")
        config.logoImages[result.value] = { label: result.label, url: result.url }
        updateOptions(); change(area, { logo: result.value })
        status.textContent = "Logo importé. Enregistrez puis publiez pour l’afficher sur le site."
        status.dataset.state = "saved"; reveal(area)
      } catch (error) {
        status.textContent = error.message; status.dataset.state = "error"
      } finally {
        fileInput.value = ""; controls.forEach(control => { control.disabled = false })
        pending -= 1; uploading(pending > 0)
      }
    })
  })
  editor.on("load", () => areas.forEach(apply))
}
