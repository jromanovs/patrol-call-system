import { Controller } from "@hotwired/stimulus"

// #179, #182: a press anywhere on a row of a list opens what its first link
// opens, as that link does for a keyboard; a press on another link or a
// button of the row keeps its own action.
export default class extends Controller {
  open(event) {
    if (event.target.closest("a, button")) return
    event.target.closest("tbody tr")?.querySelector("a")?.click()
  }
}
