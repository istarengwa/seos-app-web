export function navigationPreview(editor, navigation, area, items) {
  const document = editor.Canvas.getDocument()
  if (!document) return
  const allowed = item => navigation.visible[item.url] === true
  const link = (item, footer = false) => {
    const node = document.createElement("a")
    node.textContent = item.label
    node.href = footer ? navigation.footerUrls[item.url] || item.url : item.url
    node.addEventListener("click", event => event.preventDefault())
    return node
  }
  if (area === "header") {
    document.querySelectorAll("[data-site-navigation-links]").forEach(bar => {
      const nodes = items.flatMap(item => {
        if (!item.children) return allowed(item) ? [link(item)] : []
        const visible = item.children.filter(allowed)
        if (!visible.length) return []
        const group = document.createElement("details")
        group.className = "site-nav-group"
        const summary = document.createElement("summary")
        summary.textContent = item.label
        const chevron = document.createElement("span")
        chevron.className = "site-nav-chevron"
        chevron.setAttribute("aria-hidden", "true")
        summary.append(chevron)
        const list = document.createElement("ul")
        list.className = "site-nav-submenu"
        visible.forEach(child => {
          const li = document.createElement("li")
          li.append(link(child))
          list.append(li)
        })
        group.append(summary, list)
        return [group]
      })
      bar.replaceChildren(...nodes)
    })
    return
  }

  const footer = document.querySelector("[data-site-footer-navigation]")
  if (!footer) return
  footer.querySelectorAll(":scope > nav").forEach(nav => nav.remove())
  const group = (title, items) => {
    const visible = items.filter(allowed)
    if (!visible.length) return
    const navigation = document.createElement("nav")
    navigation.setAttribute("aria-label", `${title} — pied de page`)
    const heading = document.createElement("h2")
    heading.textContent = title
    navigation.append(heading, ...visible.map(item => link(item, true)))
    footer.append(navigation)
  }
  let standalone = []
  items.forEach(item => {
    if (!item.children) { standalone.push(item); return }
    group("Liens du site", standalone)
    standalone = []
    group(item.label, item.children)
  })
  group("Liens du site", standalone)
}
