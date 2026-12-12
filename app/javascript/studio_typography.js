export const normalizedFont = value => String(value || "").replace(/["'\s]/g, "").toLowerCase()

export function installSiteTypography(editor, root, config, changed) {
  const apply = () => {
    const document = editor.Canvas.getDocument()
    if (!document) return
    root.querySelectorAll("[data-site-font]").forEach(input => {
      const key = input.dataset.siteFont
      const value = config.settings.tokens?.[key] || config.defaultFonts[key]
      input.value = value
      document.documentElement.style.setProperty(`--${key}`, value)
      root.querySelector(`[data-site-font-preview="${key}"]`).style.fontFamily = value
    })
  }
  root.querySelectorAll("[data-site-font]").forEach(input => input.addEventListener("change", () => {
    config.settings.tokens ||= {}
    config.settings.tokens[input.dataset.siteFont] = input.value
    apply()
    changed()
  }))
  editor.on("load", () => {
    const style = editor.Canvas.getDocument().createElement("style")
    style.textContent = config.themeCss
    editor.Canvas.getDocument().head.append(style)
    apply()
  })
}
