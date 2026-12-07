import { Controller } from "@hotwired/stimulus"
import { audio } from "controllers/audio"

const STARTS = [ "pointerdown", "keydown" ]
const ENDS = [ "pointerup", "keyup" ]

// DYN-19: while a crew's SOS is not acknowledged, a signal sounds at once and
// then at every interval. A browser lets a page sound only after a click or a
// key press on it; until then the hint says so, and the first of either
// starts the sound. The hint goes once that press has ended, so that the
// page does not move under it (#200).
export default class extends Controller {
  static targets = [ "strip", "hint" ]
  static values = { interval: { type: Number, default: 5 } }

  connect() {
    if (!this.hasStripTarget) return

    this.unlock = this.unlock.bind(this)
    this.settle = this.settle.bind(this)
    for (const gesture of STARTS) document.addEventListener(gesture, this.unlock)
    // A touch counts for the browser when the finger is lifted.
    document.addEventListener("pointerup", this.unlock)
    for (const gesture of ENDS) document.addEventListener(gesture, this.settle)
    this.sound()
    this.timer = setInterval(() => this.sound(), this.intervalValue * 1000)
  }

  disconnect() {
    clearInterval(this.timer)
    for (const gesture of STARTS) document.removeEventListener(gesture, this.unlock)
    document.removeEventListener("pointerup", this.unlock)
    for (const gesture of ENDS) document.removeEventListener(gesture, this.settle)
  }

  unlock() {
    const output = audio()
    // #230: the line of the header may have started the sound in this very
    // press, when its controller loaded first; the hint still goes after it.
    if (output.state === "running") {
      if (!this.hintTarget.hidden) this.pressing = true
      return
    }

    this.pressing = true
    output.resume().then(() => {
      if (!this.pressing) this.sound()
    })
  }

  // After the click that follows the end of a press has reached its target.
  settle() {
    setTimeout(() => {
      if (!this.pressing) return

      this.pressing = false
      if (audio().state === "running") this.sound()
    })
  }

  // Two short tones; none, and the hint instead, while the sound is held back.
  sound() {
    const output = audio()
    const held = output.state !== "running"
    this.hintTarget.hidden = !held
    if (held) return

    for (const start of [ 0, 0.25 ]) {
      const tone = output.createOscillator()
      const volume = output.createGain()
      tone.frequency.value = 880
      volume.gain.value = 0.2
      tone.connect(volume).connect(output.destination)
      tone.start(output.currentTime + start)
      tone.stop(output.currentTime + start + 0.18)
    }
  }
}
