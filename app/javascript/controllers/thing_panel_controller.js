import { Controller } from "@hotwired/stimulus"

// #182: the panel beside a list of sites, cars or users takes the focus when
// a thing opens in it, and gives it back to the row of that thing when it
// closes, so that a keyboard goes from the list to the panel and back. A
// panel already open when the page loads keeps the focus where it is. A
// refused form comes back drawn over the page, which focuses nothing by
// itself: the first wrong field, the one marked autofocus, takes the focus.
export default class extends Controller {
  static values = { thing: String }

  connect() {
    this.ready = true
    this.mend = () => this.element.querySelector("[autofocus]")?.focus()
    document.addEventListener("turbo:morph", this.mend)
  }

  disconnect() {
    document.removeEventListener("turbo:morph", this.mend)
  }

  thingValueChanged(thing, before) {
    if (!this.ready) return
    if (thing) {
      this.element.querySelector("#thing-panel-title")?.focus()
    } else if (before) {
      document.querySelector(`a.thing-link[data-thing="${before}"]`)?.focus()
    }
  }
}
