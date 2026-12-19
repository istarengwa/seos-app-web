import { Controller } from "@hotwired/stimulus"
export default class extends Controller {
  close(event) {
    if (event.type === "keydown") {
      if (event.key !== "Escape" || event.defaultPrevented) return
      const focused = event.target.closest?.('details[open][data-controller~="disclosure"]')
      if (focused && focused !== this.element) return
    }
    if (event.type === "click" && this.element.contains(event.target)) return
    if (!this.element.open) return
    this.element.open = false
    if (event.type === "keydown") {
      event.preventDefault()
      this.element.querySelector("summary").focus()
    }
  }

  reset() { this.element.open = false }
}
