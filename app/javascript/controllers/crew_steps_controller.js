import { Controller } from "@hotwired/stimulus"

// #177: the step in the bar at the bottom of the crew's phone. Without a
// connection the screen says so, and a step pressed then is kept and sent
// when the connection returns; a step that could not reach the server is
// told and kept the same way. A press within a second after the button
// turned to its next step is ignored, so that a second press does not take
// the step after it.
const SETTLE = 1000

// What the bar offered last, kept over a visit that draws the screen anew.
const last = { step: null, at: 0 }

export default class extends Controller {
  static targets = ["offline", "pending"]

  connect() {
    this.follow()
    this.offlineTarget.hidden = navigator.onLine
  }

  // A new screen, or the same one refreshed in place: the time its step changed.
  follow() {
    const step = this.element.querySelector(".crew-bar [data-step]")?.dataset.step ?? null
    if (step !== last.step) {
      if (last.step !== null) last.at = Date.now()
      last.step = step
    }
  }

  guard(event) {
    const form = event.target
    if (!form.closest(".crew-bar")) return

    if (Date.now() - last.at < SETTLE) {
      event.preventDefault()
      event.stopImmediatePropagation()
    } else if (!navigator.onLine) {
      event.preventDefault()
      event.stopImmediatePropagation()
      this.keep(form)
    }
  }

  // A step sent that did not reach the server waits for the connection.
  lost(event) {
    const form = event.target.closest?.("form")
    if (form?.closest(".crew-bar")) this.keep(form)
  }

  keep(form) {
    this.pending = form
    const name = form.querySelector("[data-step]")?.textContent.trim() ?? ""
    this.pendingTarget.textContent = this.pendingTarget.dataset.words.replace("%{step}", name)
    this.pendingTarget.hidden = false
  }

  offline() {
    this.offlineTarget.hidden = false
  }

  online() {
    this.offlineTarget.hidden = true
    const form = this.pending
    this.pending = null
    this.pendingTarget.hidden = true
    if (form?.isConnected) form.requestSubmit()
  }
}
