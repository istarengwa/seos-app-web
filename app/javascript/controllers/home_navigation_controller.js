import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.refresh()
  }

  refresh() {
    const height = this.element.offsetHeight
    const scrolling = window.scrollY > height
    if (this.element.hasAttribute("data-scrolled") !== scrolling) {
      this.element.toggleAttribute("data-scrolled", scrolling)
    }
  }

  reset() {
    this.element.removeAttribute("data-scrolled")
  }
}
