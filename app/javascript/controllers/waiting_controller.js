import { Controller } from "@hotwired/stimulus"

// DYN-03: the waiting time of every active call on the board, the minutes
// since its car was dispatched, and its handling time in the call list are
// recounted once a minute in the browser, without asking the server; each
// counts from the time in its data-received-at. Only the number is put anew:
// the words around it stay as the server wrote them, in the language of the
// page. #199: a call that waits for a car moves on to the level its minutes
// reach; the server wrote the words of every level, and the level shows one.
export default class extends Controller {
  static targets = ["minutes", "level"]

  connect() {
    this.timer = setInterval(() => this.recount(), 60_000)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  recount() {
    const now = Date.now()
    for (const cell of this.minutesTargets) {
      cell.textContent = cell.textContent.replace(/\d+/, this.since(cell, now))
    }
    for (const card of this.levelTargets) {
      card.dataset.waitLevel = this.level(this.since(card, now), card.dataset)
    }
  }

  level(minutes, { warnAfter, overdueAfter }) {
    if (minutes >= Number(overdueAfter)) return "overdue"
    if (minutes >= Number(warnAfter)) return "warning"
    return "none"
  }

  // A phone clock a little ahead never makes the minutes run below zero.
  since(element, now) {
    return Math.max(0, Math.floor((now - Date.parse(element.dataset.receivedAt)) / 60_000))
  }
}
