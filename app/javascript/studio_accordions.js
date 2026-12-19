const plain = value => String(value).trim()
const escapeHtml = value => plain(value).replace(/[&<>]/g, character => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" })[character])

export function installStudioAccordions(editor, root) {
  const panel = root.querySelector("[data-studio-accordion-edit]")
  const toggle = panel.querySelector("[data-studio-accordion-toggle]")
  const fields = panel.querySelector("[data-studio-accordion-fields]")
  const input = fields.querySelector("[data-studio-accordion-question]")
  const textarea = fields.querySelector("[data-studio-accordion-answer]")
  let accordion, questionModel, answerModel

  const paint = () => {
    panel.hidden = !accordion
    const open = Boolean(accordion?.open)
    toggle.setAttribute("aria-expanded", String(open))
    toggle.textContent = open ? "Replier la réponse" : "Déplier la réponse"
  }

  const select = component => {
    accordion?.removeEventListener("toggle", paint)
    let model = component
    while (model && model.get("tagName") !== "details") model = model.parent()
    accordion = model?.getEl()
    if (accordion?.closest("[data-studio-chrome]")) accordion = null
    accordion?.addEventListener("toggle", paint)

    // Existing rich responses remain intact; edit them in the opened canvas.
    const structured = accordion && model.getAttributes()["data-studio-faq"] === "true"
    questionModel = structured ? model.components().find(child => child.get("tagName") === "summary") : null
    answerModel = structured ? model.components().find(child => child.getAttributes()["data-studio-faq-answer"] === "true") : null
    fields.hidden = !(questionModel && answerModel)
    if (!fields.hidden) {
      input.value = plain(questionModel.getEl()?.textContent || "")
      textarea.value = Array.from(answerModel.getEl()?.children || [], child => plain(child.textContent)).join("\n")
    }
    paint()
  }

  editor.on("component:selected", select)
  editor.on("component:deselected component:remove", () => select(editor.getSelected()))
  toggle.addEventListener("click", () => {
    if (!accordion) return
    // A view-only expansion: do not change the model, dirty state, or saved HTML.
    accordion.open = !accordion.open
    paint()
  })
  input.addEventListener("change", () => {
    if (questionModel && plain(input.value)) questionModel.components(escapeHtml(input.value))
  })
  textarea.addEventListener("change", () => {
    if (answerModel && plain(textarea.value)) {
      answerModel.components(plain(textarea.value).split(/\r?\n+/).filter(line => plain(line)).map(line => `<p>${escapeHtml(line)}</p>`).join(""))
    }
  })
}
