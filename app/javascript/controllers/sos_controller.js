import { Controller } from "@hotwired/stimulus"
import { audio } from "controllers/audio"

const GESTURES = [ "pointerdown", "pointerup", "keydown" ]

// DYN-19: while a crew's SOS is not acknowledged, a signal sounds at once and
// then at every interval. A browser lets a page sound only after a click or a
// key press on it; until then the hint says so, and the first of either
// starts the sound.
export default class extends Controller {
  static targets = [ "strip", "hint" ]
  static values = { interval: { type: Number, default: 5 } }

  connect() {
    if (!this.hasStripTarget) return

    this.unlock = this.unlock.bind(this)
    // A touch counts for the browser when the finger is lifted.
    for (const gesture of GESTURES) document.addEventListener(gesture, this.unlock)
    this.sound()
    this.timer = setInterval(() => this.sound(), this.intervalValue * 1000)
  }

  disconnect() {
    clearInterval(this.timer)
    for (const gesture of GESTURES) document.removeEventListener(gesture, this.unlock)
  }

  unlock() {
    const output = audio()
    if (output.state === "running") return

    output.resume().then(() => this.sound())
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
