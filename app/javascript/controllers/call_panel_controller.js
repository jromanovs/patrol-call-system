import { Controller } from "@hotwired/stimulus"

// #179: the panel beside the call list takes the focus when a call opens in
// it, and gives it back to the row of that call when it closes, so that a
// keyboard goes from the list to the call and back without starting over.
export default class extends Controller {
  static values = { call: String }

  callValueChanged(call, before) {
    if (call) {
      this.element.querySelector("#call-panel-title")?.focus()
    } else if (before) {
      document.querySelector(`a.call-link[data-call="${before}"]`)?.focus()
    }
  }
}
