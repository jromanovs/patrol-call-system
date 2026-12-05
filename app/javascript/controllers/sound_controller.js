import { Controller } from "@hotwired/stimulus"
import { audio } from "controllers/audio"

const STARTS = [ "pointerdown", "keydown" ]
const ENDS = [ "pointerup", "keyup" ]

// #200: while the browser holds the sound of an SOS back, the staff are told
// by a line under the header. The first click, tap or key press anywhere
// turns the sound on, and a screen reader is told so. The line goes only
// once that press has ended, so that the page does not move under it and
// the press lands where it was aimed.
export default class extends Controller {
  static targets = [ "sign", "status" ]

  connect() {
    this.unlock = this.unlock.bind(this)
    this.settle = this.settle.bind(this)
    for (const gesture of STARTS) document.addEventListener(gesture, this.unlock)
    // A touch counts for the browser when the finger is lifted.
    document.addEventListener("pointerup", this.unlock)
    for (const gesture of ENDS) document.addEventListener(gesture, this.settle)
    this.show()
  }

  disconnect() {
    for (const gesture of STARTS) document.removeEventListener(gesture, this.unlock)
    document.removeEventListener("pointerup", this.unlock)
    for (const gesture of ENDS) document.removeEventListener(gesture, this.settle)
  }

  unlock() {
    const output = audio()
    if (output.state === "running") return

    this.pressing = true
    output.resume().then(() => {
      this.statusTarget.textContent = this.statusTarget.dataset.on
      if (!this.pressing) this.show()
    })
  }

  // After the click that follows the end of a press has reached its target.
  settle() {
    setTimeout(() => {
      this.pressing = false
      this.show()
    })
  }

  show() {
    const held = audio().state !== "running"
    for (const sign of this.signTargets) sign.hidden = !held
  }
}
