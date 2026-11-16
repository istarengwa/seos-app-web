import { sectionFor } from "./studio_section_controls"

const escape = value => String(value || "").replace(/[&<>"]/g, char => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[char])
const freshPrefix = () => `stpl-${crypto.randomUUID().replaceAll("-", "").slice(0, 16)}`
const remapIds = (value, ids) => value.replace(/#([a-zA-Z][\w-]*)/g, (match, id) => ids.get(id) ? `#${ids.get(id)}` : match)

// Keep a section's styles inside its copy, including responsive rules and animations.
function copyCss(css, rootId, ids, prefix) {
  const sheet = new CSSStyleSheet()
  sheet.replaceSync(css)
  const animations = new Map()
  const collect = rules => Array.from(rules).forEach(rule => {
    if (rule.type === CSSRule.KEYFRAMES_RULE) animations.set(rule.name, `${prefix}-${rule.name.replace(/^(stpl-[a-f0-9]+-)+/, "")}`)
    else if (rule.cssRules) collect(rule.cssRules)
  })
  collect(sheet.cssRules)
  const animationNames = value => value.replace(/[a-zA-Z_][\w-]*/g, name => animations.get(name) || name)
  const declarations = style => Array.from(style).map(property => {
    const value = style.getPropertyValue(property)
    return `${property}:${/^(?:-webkit-)?animation(?:-name)?$/.test(property) ? animationNames(value) : value}${style.getPropertyPriority(property) ? " !important" : ""};`
  }).join("")
  const render = rules => Array.from(rules).map(rule => {
    if (rule.type === CSSRule.STYLE_RULE) {
      let selector = rule.selectorText
      // Re-saving a copy must replace its scope instead of nesting it forever.
      while (/^:where\(#stpl-[\w-]+,\s*#stpl-[\w-]+ \*\):is\([\s\S]*\)$/.test(selector)) selector = selector.slice(selector.indexOf(":is(") + 4, -1)
      selector = remapIds(selector, ids)
      return `:where(#${rootId},#${rootId} *):is(${selector}){${declarations(rule.style)}}`
    }
    if (rule.type === CSSRule.KEYFRAMES_RULE) return `@keyframes ${animations.get(rule.name)}{${Array.from(rule.cssRules).map(frame => `${frame.keyText}{${declarations(frame.style)}}`).join("")}}`
    if (rule.cssRules && /^@(media|supports|container|layer)\b/.test(rule.cssText)) return `${rule.cssText.slice(0, rule.cssText.indexOf("{"))}{${render(rule.cssRules)}}`
    return ""
  }).join("\n")
  return render(sheet.cssRules)
}

function templateContent(record, config) {
  const fragment = document.createElement("template")
  fragment.innerHTML = record.document.html
  const section = fragment.content.firstElementChild
  const prefix = freshPrefix()
  const ids = new Map()
  const nodes = [section, ...section.querySelectorAll("*")]
  nodes.filter(node => node.id).forEach((node, index) => ids.set(node.id, `${prefix}-${index}`))
  nodes.forEach(node => {
    if (node.id) node.id = ids.get(node.id)
    for (const attribute of Array.from(node.attributes)) {
      if (["href", "fill", "stroke", "style"].includes(attribute.name)) node.setAttribute(attribute.name, remapIds(attribute.value, ids))
      if (["for", "aria-labelledby", "aria-describedby", "aria-controls", "aria-owns", "aria-activedescendant", "aria-details", "headers"].includes(attribute.name)) node.setAttribute(attribute.name, attribute.value.split(/\s+/).map(id => ids.get(id) || id).join(" "))
    }
    node.removeAttribute("data-studio-block")
    node.removeAttribute("data-app-feature-disabled")
  })
  if (!section.id) section.id = `${prefix}-root`
  section.setAttribute("data-studio-custom-section", "true")
  section.setAttribute("data-studio-template-id", record.id)
  section.setAttribute("data-studio-template-instance", prefix)
  section.removeAttribute("data-app-feature")
  if (record.feature) {
    section.setAttribute("data-app-feature", record.feature)
    if (!config.enabledFeatures[record.feature]) section.setAttribute("data-app-feature-disabled", config.featureBindings[record.feature])
  }
  const css = copyCss(record.document.css, section.id, ids, prefix)
  return `${css ? `<style>${css}</style>` : ""}${section.outerHTML}`
}

export function installSectionTemplates(editor, root, config, { addBlock, updateLibrary, csrf }) {
  const dialog = root.querySelector("[data-template-dialog]")
  const form = dialog.querySelector("form")
  const manager = root.querySelector("[data-template-manager]")
  const error = dialog.querySelector("[data-template-error]")
  const managerError = manager.querySelector("[data-template-manager-error]")
  const libraryStatus = root.querySelector("[data-template-library-status]")
  const saveButton = root.querySelector("[data-template-save]")
  const updateButton = root.querySelector("[data-template-update]")
  let records = [], loading, loaded = false, editing, captured, returnToManager = false, filter = "active", submitting = false

  const request = async (url, method = "GET", body) => {
    const response = await fetch(url, { method, headers: { "Content-Type": "application/json", "Accept": "application/json", "X-CSRF-Token": csrf }, body: body && JSON.stringify(body) })
    const data = await response.json()
    if (!response.ok) throw new Error(data.error || "La bibliothèque est indisponible. Réessayez.")
    return data
  }
  const featureName = record => config.featureBindings[record.feature] || "Toujours visible"
  const synchronize = () => {
    const section = sectionFor(editor.getSelected())
    root.querySelector("[data-section-template-controls]").hidden = !section
    saveButton.disabled = !section
    const record = records.find(record => !record.archived && String(record.id) === String(section?.getAttributes()["data-studio-template-id"]))
    updateButton.hidden = !record
  }
  const register = record => {
    const id = `custom-${record.id}`
    editor.BlockManager.remove(`seos-${id}`)
    if (record.archived) return
    const block = addBlock(id, record.name, () => templateContent(record, config), "Mes modèles", "section")
    // GrapesJS uses this shape to validate drops before calling the copy factory.
    block.set("dragDef", { tagName: "section", attributes: { "data-studio-custom-section": "true" } })
    block.set("label", `<strong>${escape(record.name)}</strong><span class="studio-template-block-description">${escape(record.description)}</span><span class="studio-template-badge">${escape(featureName(record))}</span><button type="button" class="visual-template-add" tabindex="-1" aria-label="Ajouter ${escape(record.name)}">＋</button>`)
    block.set("attributes", { ...block.get("attributes"), "data-search": `${record.name} ${record.description} ${featureName(record)}`.toLowerCase() })
    editor.BlockManager.getCategories().get("section-Mes modèles")?.set("open", true)
  }
  const renderList = () => {
    const visible = records.filter(record => record.archived === (filter === "archived"))
    manager.querySelector("[data-template-list]").innerHTML = visible.length ? visible.map(record => `<article class="studio-template-record" data-template-record="${record.id}"><div><h3>${escape(record.name)}</h3><p>${escape(record.description)}</p><span class="studio-template-badge">${escape(featureName(record))}</span></div><div class="studio-template-record-actions">${record.archived ? '<button type="button" data-template-action="restore">Restaurer</button>' : '<button type="button" data-template-action="edit">Nom et fonctionnalité</button><button type="button" data-template-action="archive">Archiver</button>'}</div></article>`).join("") : `<p class="studio-template-empty">${filter === "archived" ? "Aucun modèle archivé." : "Aucun modèle enregistré. Sélectionnez une section, puis ouvrez Réglages → Modèle de section → Enregistrer comme modèle."}</p>`
  }
  const replace = record => {
    records = records.filter(item => item.id !== record.id).concat(record).sort((a, b) => a.name.localeCompare(b.name, "fr"))
    register(record); updateLibrary(); renderList(); synchronize()
  }
  const load = (force = false) => {
    if (loading) return loading
    if (loaded && !force) return Promise.resolve()
    libraryStatus.textContent = "Chargement des modèles…"
    loading = request(config.sectionTemplatesUrl).then(data => {
      records.forEach(record => editor.BlockManager.remove(`seos-custom-${record.id}`))
      records = data.templates; records.forEach(register); loaded = true
      updateLibrary(); renderList(); synchronize(); libraryStatus.textContent = ""
    }).catch(failure => { libraryStatus.textContent = failure.message; throw failure }).finally(() => { loading = null })
    return loading
  }
  const open = (record, content, fromManager = false) => {
    editing = record; captured = content; returnToManager = fromManager
    if (manager.open) manager.close()
    form.reset()
    form.elements.name.value = record?.name || ""
    form.elements.description.value = record?.description || ""
    form.elements.feature.value = (record ? record.feature : sectionFor(editor.getSelected())?.getAttributes()["data-app-feature"]) || ""
    dialog.querySelector("[data-template-title]").textContent = record ? `Modifier « ${record.name} »` : "Enregistrer un modèle"
    dialog.querySelector("[data-template-explanation]").textContent = record && content ? "Le contenu du modèle sera remplacé par cette section. Les copies déjà placées dans les pages restent intactes." : "Retrouvez cette composition sur toutes les pages. Les copies déjà placées restent indépendantes du modèle."
    error.textContent = ""; dialog.showModal(); form.elements.name.focus()
  }
  const capture = () => {
    const section = sectionFor(editor.getSelected())
    if (!section) return null
    return { version: 1, html: section.toHTML(), css: editor.getCss({ component: section, avoidProtected: true, keepUnusedStyles: false }) || "" }
  }
  saveButton.addEventListener("click", () => { const content = capture(); if (content) open(null, content) })
  updateButton.addEventListener("click", async () => {
    try {
      await load()
      const id = sectionFor(editor.getSelected())?.getAttributes()["data-studio-template-id"]
      const record = records.find(item => !item.archived && String(item.id) === String(id))
      if (record) open(record, capture())
    } catch (failure) { libraryStatus.textContent = failure.message }
  })
  root.querySelectorAll("[data-library-view='sections']").forEach(button => button.addEventListener("click", () => { load().catch(() => {}) }))
  root.querySelector("[data-template-manage]").addEventListener("click", async () => {
    managerError.textContent = ""; manager.showModal()
    manager.querySelector("[data-template-list]").textContent = "Chargement…"
    try { await load(true) } catch (failure) { managerError.textContent = failure.message }
  })
  dialog.querySelectorAll("[data-template-close]").forEach(button => button.addEventListener("click", () => dialog.close()))
  dialog.addEventListener("close", () => { if (returnToManager) { returnToManager = false; manager.showModal() } })
  dialog.addEventListener("cancel", event => { if (submitting) event.preventDefault() })
  manager.querySelector("[data-template-manager-close]").addEventListener("click", () => manager.close())
  manager.querySelectorAll("[data-template-filter]").forEach(button => button.addEventListener("click", () => {
    filter = button.dataset.templateFilter
    manager.querySelectorAll("[data-template-filter]").forEach(item => item.setAttribute("aria-pressed", item === button))
    renderList()
  }))
  form.addEventListener("submit", async event => {
    event.preventDefault()
    const submit = form.querySelector("[type='submit']")
    if (submitting) return
    submitting = true; error.textContent = ""
    const section = sectionFor(editor.getSelected())
    const createsCopy = captured && !editing
    const attributes = { name: form.elements.name.value, description: form.elements.description.value, feature: form.elements.feature.value, ...(captured ? { document: captured } : {}), ...(editing ? { lock_version: editing.lock_version } : {}) }
    Array.from(form.elements).forEach(element => { element.disabled = true })
    submit.textContent = "Enregistrement…"
    try {
      const data = await request(`${config.sectionTemplatesUrl}${editing ? `/${editing.id}` : ""}`, editing ? "PATCH" : "POST", { section_template: attributes })
      replace(data.template)
      if (createsCopy) section?.addAttributes({ "data-studio-template-id": data.template.id })
      synchronize(); dialog.close()
      libraryStatus.textContent = "Modèle enregistré dans Mes modèles."
    } catch (failure) { error.textContent = failure.message }
    finally {
      submitting = false
      Array.from(form.elements).forEach(element => { element.disabled = false })
      submit.textContent = "Enregistrer le modèle"
    }
  })
  manager.addEventListener("click", async event => {
    const button = event.target.closest("[data-template-action]")
    if (!button) return
    const record = records.find(item => String(item.id) === button.closest("[data-template-record]").dataset.templateRecord)
    if (button.dataset.templateAction === "edit") { open(record, null, true); return }
    button.disabled = true; managerError.textContent = ""
    try {
      const restore = button.dataset.templateAction === "restore"
      const data = await request(`${config.sectionTemplatesUrl}/${record.id}${restore ? "/restore" : ""}`, restore ? "PATCH" : "DELETE", { lock_version: record.lock_version })
      replace(data.template)
    } catch (failure) { managerError.textContent = failure.message; button.disabled = false }
  })
  editor.on("component:selected", () => {
    synchronize()
    if (sectionFor(editor.getSelected())?.getAttributes()["data-studio-template-id"] && !loaded) load().catch(() => {})
  })
}
