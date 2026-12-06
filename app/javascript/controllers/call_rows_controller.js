import { Controller } from "@hotwired/stimulus"

// #179: a press anywhere on a row of the call list opens its call, as the
// link of the row does for a keyboard; a press on another link or a button
// of the row keeps its own action.
export default class extends Controller {
  open(event) {
    if (event.target.closest("a, button")) return
    event.target.closest("tr.call-line")?.querySelector("a.call-link")?.click()
  }
}
