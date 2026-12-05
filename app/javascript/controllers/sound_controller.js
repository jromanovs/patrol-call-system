import { Controller } from "@hotwired/stimulus"
import { audio } from "controllers/audio"

const GESTURES = [ "pointerdown", "pointerup", "keydown" ]

// #200: while the browser holds the sound of an SOS back, the staff are told,
// in the header or as a line under it on a narrow window. The first click,
// tap or key press anywhere turns the sound on, and the sign goes; a screen
// reader is told that the sound is on.
export default class extends Controller {
  static targets = [ "sign", "status" ]

  connect() {
    this.unlock = this.unlock.bind(this)
    for (const gesture of GESTURES) document.addEventListener(gesture, this.unlock)
    this.show()
  }

  disconnect() {
    for (const gesture of GESTURES) document.removeEventListener(gesture, this.unlock)
  }

  unlock() {
    const output = audio()
    if (output.state === "running") return

    output.resume().then(() => {
      this.show()
      this.statusTarget.textContent = this.statusTarget.dataset.on
    })
  }

  show() {
    const held = audio().state !== "running"
    for (const sign of this.signTargets) sign.hidden = !held
  }
}
