import { navigationPreview } from "./studio_navigation_preview"

const areas = ["header", "footer"]
const isGroup = item => Array.isArray(item.children)

export function installSiteNavigation(editor, root, config, changed) {
  const panel = root.querySelector('[data-studio-panel="navigation"]')
  const navigation = config.navigation
  if (!panel || !navigation) return
  const state = Object.fromEntries(areas.map(area => [area, structuredClone(navigation[area])]))
  const dirty = new Set()
  const openGroups = new Set()
  const status = panel.querySelector("[data-navigation-status]")
  const required = new Set(navigation.requiredFooter)
  const choices = navigation.destinations
  const option = choices.find(item => item.url === "/") || choices[0] || { label: "Accueil", url: "/" }
  const doc = root.ownerDocument

  function node(tag, className = "", copy = "") {
    const element = doc.createElement(tag)
    element.className = className
    element.textContent = copy
    return element
  }

  function button(label, callback, disabled = false, ariaLabel = null) {
    const element = node("button", "", label)
    element.type = "button"
    element.disabled = disabled
    if (ariaLabel) element.setAttribute("aria-label", ariaLabel)
    element.addEventListener("click", callback)
    return element
  }

  function field(label, input) {
    const element = node("label", "", label)
    element.append(input)
    return element
  }

  function commit(area) {
    config.settings.site ||= {}
    config.settings.site[area] ||= {}
    config.settings.site[area].links = structuredClone(state[area])
    if (area === "footer") config.settings.site.footer.managed_links = true
    dirty.add(area)
    changed()
    navigationPreview(editor, navigation, area, state[area])
  }

  function rebuild(area, focusPath, message) {
    commit(area)
    render(area)
    if (focusPath) panel.querySelector(`[data-navigation-content="${area}"] [data-nav-focus="${focusPath}"]`)?.focus()
    status.textContent = message
  }

  function row(area, container, index, parent = "") {
    const item = container[index]
    const path = parent === "" ? String(index) : `${parent}-${index}`
    const entry = node("li", "studio-nav-entry")
    entry.dataset.navEntry = path
    const title = node("input")
    title.type = "text"
    title.value = item.label
    title.required = true
    title.maxLength = Math.max(100, item.label.length)
    title.dataset.navFocus = path
    title.addEventListener("input", () => { item.label = title.value; commit(area) })
    entry.append(field(isGroup(item) ? "Nom du groupe" : "Libellé du lien", title))

    if (!isGroup(item)) {
      const destination = node("select")
      destination.disabled = area === "footer" && required.has(item.url)
      if (!choices.some(value => value.url === item.url)) destination.add(new Option(`Lien existant : ${item.url}`, item.url))
      choices.forEach(value => destination.add(new Option(value.label, value.url)))
      destination.value = item.url
      destination.addEventListener("change", () => {
        const previous = choices.find(value => value.url === item.url)
        const next = choices.find(value => value.url === destination.value)
        if (next && (previous?.label === item.label || !item.label.trim())) { item.label = next.label; title.value = next.label }
        item.url = destination.value
        commit(area)
      })
      entry.append(field("Page de destination", destination))
    }

    const actions = node("div", "studio-nav-actions")
    const move = (offset, copy) => {
      const target = index + offset
      return button(copy, () => {
        if (target < 0 || target >= container.length) return
        ;[container[target], container[index]] = [container[index], container[target]]
        rebuild(area, parent === "" ? String(target) : `${parent}-${target}`, "Ordre modifié dans ce brouillon.")
      }, target < 0 || target >= container.length, `${copy} : ${item.label}`)
    }
    const lastChild = parent !== "" && container.length === 1
    const protectedLink = area === "footer" && (isGroup(item) ? item.children.some(child => required.has(child.url)) : required.has(item.url))
    actions.append(move(-1, "Monter"), move(1, "Descendre"), button("Retirer", () => {
      container.splice(index, 1)
      const target = Math.min(index, container.length - 1)
      rebuild(area, target < 0 ? null : parent === "" ? String(target) : `${parent}-${target}`, "Élément retiré du brouillon.")
    }, lastChild || protectedLink, `Retirer : ${item.label}`))
    entry.append(actions)
    if (protectedLink && !isGroup(item)) entry.append(node("p", "studio-v2-panel-help", "Ce lien légal doit rester accessible."))

    if (isGroup(item)) {
      const children = node("ul", "studio-nav-list studio-nav-children")
      item.children.forEach((_, child) => children.append(row(area, item.children, child, path)))
      const tools = node("div", "studio-nav-actions")
      tools.append(button("Ajouter un lien au groupe", () => {
        const child = item.children.length
        item.children.push({ ...option })
        rebuild(area, `${path}-${child}`, "Lien ajouté au brouillon.")
      }, item.children.length >= navigation.groupLimit))
      const disclosure = node("details", "studio-nav-submenu-editor")
      disclosure.open = openGroups.has(item)
      disclosure.addEventListener("toggle", () => {
        if (disclosure.open) openGroups.add(item)
        else openGroups.delete(item)
      })
      disclosure.append(node("summary", "", `Sous-liens (${item.children.length})`), children, tools)
      entry.append(disclosure)
    }
    return entry
  }

  function render(area) {
    const target = panel.querySelector(`[data-navigation-content="${area}"]`)
    const list = node("ul", "studio-nav-list")
    state[area].forEach((_, index) => list.append(row(area, state[area], index)))
    const actions = node("div", "studio-nav-actions")
    const full = state[area].length >= navigation.limit
    actions.append(button("Ajouter un lien", () => {
      const index = state[area].length
      state[area].push({ ...option })
      rebuild(area, String(index), "Lien ajouté au brouillon.")
    }, full), button(area === "header" ? "Ajouter un menu déroulant" : "Ajouter un groupe de liens", () => {
      const index = state[area].length
      const group = { label: area === "header" ? "Nouveau menu" : "Nouveau groupe", children: [{ ...option }] }
      state[area].push(group)
      openGroups.add(group)
      rebuild(area, String(index), "Groupe ajouté au brouillon.")
    }, full))
    target.replaceChildren(actions, list)
  }

  panel.querySelectorAll("[data-navigation-area]").forEach(tab => tab.addEventListener("click", () => {
    const selected = tab.dataset.navigationArea
    panel.querySelectorAll("[data-navigation-area]").forEach(button => button.setAttribute("aria-pressed", String(button === tab)))
    areas.forEach(area => { panel.querySelector(`[data-navigation-content="${area}"]`).hidden = area !== selected })
  }))
  editor.on("load", () => dirty.forEach(area => navigationPreview(editor, navigation, area, state[area])))
  areas.forEach(render)
}
