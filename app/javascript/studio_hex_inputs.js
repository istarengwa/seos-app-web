export function normalizeHex(value) {
  const match = String(value).trim().match(/^#?([\da-f]{6})$/i)
  return match ? `#${match[1].toUpperCase()}` : null
}

export function installHexInputs(root) {
  const fields = Array.from(root.querySelectorAll("[data-studio-color-picker]"), group => ({
    picker: group.querySelector('input[type="color"]'),
    input: group.querySelector("[data-hex-input]"),
    error: group.querySelector("[data-hex-error]")
  }))
  const update = ({ input, error }, invalid = false) => {
    input.setAttribute("aria-invalid", String(invalid))
    error.hidden = !invalid
  }
  const refresh = (force = false) => fields.forEach(group => {
    if (!force && group.input === group.input.ownerDocument.activeElement) return
    group.input.value = normalizeHex(group.picker.value) || ""
    update(group)
  })
  fields.forEach(group => {
    const { picker, input } = group
    picker.addEventListener("input", () => refresh())
    input.addEventListener("input", () => {
      const color = normalizeHex(input.value)
      update(group, !color && input.value.trim() !== "")
      if (!color || picker.value.toUpperCase() === color) return
      picker.value = color
      picker.dispatchEvent(new Event("input", { bubbles: true }))
    })
    input.addEventListener("change", () => {
      const color = normalizeHex(input.value)
      if (color) input.value = color
      else if (!input.value.trim()) { input.value = normalizeHex(picker.value) || ""; update(group) }
    })
  })
  root.addEventListener("change", () => queueMicrotask(() => refresh()))
  refresh(true)
  return refresh
}
