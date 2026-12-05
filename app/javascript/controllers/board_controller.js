import { Controller } from "@hotwired/stimulus"
import { settle } from "controllers/fresh_mark"

// DSP-03: the calls of the main screen beside the map. Which rows are open
// is known here, and put back after a refresh of the page, which brings them
// closed. Whether the legend is open is kept on the <html> element, which a
// refresh leaves alone, and in a cookie, from which the server draws the next
// visit the same way.
export default class extends Controller {
  static targets = [ "card" ]

  connect() {
    this.unfolded = new Set()
    this.settling = new WeakSet()
    this.refresh = this.refresh.bind(this)
    this.rest = this.rest.bind(this)
    document.addEventListener("turbo:morph", this.refresh)
    document.addEventListener("turbo:before-cache", this.rest)
    this.refresh()
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.rest)
    document.removeEventListener("turbo:morph", this.refresh)
  }

  // DYN-10: a page Turbo keeps for the way back comes back as it was kept;
  // with the mark on it a card would pulse anew, however old its call.
  rest() {
    for (const card of this.cardTargets) card.classList.remove("fresh")
  }

  // A press opens a row to its facts and actions; a second one closes it.
  fold({ currentTarget }) {
    const details = currentTarget.getAttribute("aria-controls")
    if (!this.unfolded.delete(details)) this.unfolded.add(details)
    this.foldRows()
  }

  foldRows() {
    for (const button of this.element.querySelectorAll(".call-row-button")) {
      const details = button.getAttribute("aria-controls")
      const open = this.unfolded.has(details)
      button.setAttribute("aria-expanded", String(open))
      document.getElementById(details).hidden = !open
    }
  }

  toggleLegend() {
    this.keep("legend", this.chosen("legend") === "open" ? null : "open")
  }

  // A call's site, shown on the map with its details.
  show({ params: { site } }) {
    window.dispatchEvent(new CustomEvent("board:show", { detail: { site } }))
    this.mark({ detail: { site } })
  }

  // A site picked on the map marks its calls and brings the first into view,
  // open to its facts and actions (#168).
  mark({ detail: { site } }) {
    this.marked = site
    this.markCards()
    const card = this.cardTargets.find((each) => each.dataset.site === site)
    const details = card?.querySelector(".call-row-button")?.getAttribute("aria-controls")
    if (details) {
      this.unfolded.add(details)
      this.foldRows()
    }
    card?.scrollIntoView({ block: "nearest" })
  }

  markCards() {
    for (const card of this.cardTargets) card.classList.toggle("marked", card.dataset.site === this.marked)
  }

  chosen(choice) {
    return document.documentElement.dataset[choice]
  }

  // For a year, the cookie named as BoardHelper reads it.
  keep(choice, value) {
    if (value) document.documentElement.dataset[choice] = value
    else delete document.documentElement.dataset[choice]
    const secure = location.protocol === "https:" ? "; secure" : ""
    document.cookie = `board_${choice}=${value ?? ""}; path=/; max-age=${value ? 31536000 : 0}; samesite=lax${secure}`
    this.refresh()
  }

  // The buttons tell the state of what they control, also after a refresh of
  // the page has put back their markup. A card that came with the refresh
  // marked fresh is seen here (DYN-10).
  refresh() {
    this.element.querySelector(".legend-button")?.setAttribute("aria-expanded", String(this.chosen("legend") === "open"))
    this.foldRows()
    this.markCards()
    settle(this.cardTargets, this.settling)
  }
}
