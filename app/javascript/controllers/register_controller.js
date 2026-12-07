import { Controller } from "@hotwired/stimulus"

// #174: the form of a new call in the column of the board. The site field
// offers the sites that match what is typed (WAI-ARIA combobox: the arrow keys
// move, Enter takes, Escape closes); the chosen site shows its card and is
// joined on the map to the car it is offered. The buttons wait for a site and,
// for an alarm, for its type, and say what they wait for. A refresh of the
// board keeps the form: its frame stays as it is until the form is sent or
// cancelled.
export default class extends Controller {
  static targets = ["form", "site", "query", "options", "search", "chosen", "card", "kinds", "alarm", "client",
                    "priority", "zone", "zoneError", "why", "send", "sign", "other", "plain"]
  static values = { search: String }

  connect() {
    this.frame = this.element.closest("turbo-frame")
    this.frame?.setAttribute("data-turbo-permanent", "")
    this.ready()
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  // The form is sent or cancelled: the board may draw its frame anew.
  release() {
    this.frame?.removeAttribute("data-turbo-permanent")
    window.dispatchEvent(new CustomEvent("board:pick"))
  }

  search() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.ask(this.queryTarget.value.trim()), 150)
  }

  async ask(text) {
    if (!text) return this.close()

    const response = await fetch(`${this.searchValue}?${new URLSearchParams({ q: text })}`, { headers: { Accept: "text/html" } })
    if (!response.ok || text !== this.queryTarget.value.trim()) return

    this.optionsTarget.innerHTML = await response.text()
    this.optionsTarget.hidden = false
    this.queryTarget.setAttribute("aria-expanded", "true")
    this.mark(this.options[0])
  }

  get options() {
    return [...this.optionsTarget.querySelectorAll("[role=option]")]
  }

  move(event) {
    const options = this.options
    const at = options.findIndex((option) => option.getAttribute("aria-selected") === "true")
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      const step = event.key === "ArrowDown" ? 1 : -1
      this.mark(options[(at + step + options.length) % options.length])
    } else if (event.key === "Enter") {
      event.preventDefault()
      if (options[at]) this.choose(options[at])
    } else if (event.key === "Escape") {
      this.close()
    }
  }

  mark(option) {
    for (const other of this.options) other.setAttribute("aria-selected", String(other === option))
    if (option) {
      this.queryTarget.setAttribute("aria-activedescendant", option.id)
      option.scrollIntoView({ block: "nearest" })
    } else {
      this.queryTarget.removeAttribute("aria-activedescendant")
    }
  }

  pick(event) {
    const option = event.target.closest("[role=option]")
    if (option) this.choose(option)
  }

  choose(option) {
    const { site, car, carSign, place, from } = option.dataset
    this.siteTarget.value = site
    this.cardTarget.replaceChildren(option.querySelector("template").content.cloneNode(true))
    this.sendTarget.value = car ?? ""
    this.signTarget.textContent = carSign ?? ""
    this.formTarget.dataset.car = car ? "yes" : "none"
    this.formTarget.dataset.chosen = ""
    this.close()
    this.searchTarget.hidden = true
    this.chosenTarget.hidden = false
    this.kindsTarget.hidden = false
    window.dispatchEvent(new CustomEvent("board:pick", { detail: { place: JSON.parse(place), from: from && JSON.parse(from) } }))
    this.ready()
    this.firstChoice()?.focus()
  }

  // Another site: the field again, with what was typed.
  change() {
    this.siteTarget.value = ""
    delete this.formTarget.dataset.chosen
    this.chosenTarget.hidden = true
    this.searchTarget.hidden = false
    window.dispatchEvent(new CustomEvent("board:pick"))
    this.ready()
    this.queryTarget.focus()
  }

  close() {
    this.optionsTarget.hidden = true
    this.queryTarget.setAttribute("aria-expanded", "false")
    this.queryTarget.removeAttribute("aria-activedescendant")
  }

  kind() {
    const kind = this.formTarget.querySelector("input[name='call[kind]']:checked").value
    this.formTarget.dataset.kind = kind
    for (const [ fieldset, shown ] of [ [ this.alarmTarget, kind === "alarm" ], [ this.clientTarget, kind === "client" ] ]) {
      fieldset.hidden = !shown
      fieldset.disabled = !shown
    }
    this.tellPriority()
    this.ready()
  }

  typed() {
    this.tellPriority()
    this.ready()
  }

  // The priority the call will take: of its type for an alarm, normal for a
  // client call (BR-2).
  tellPriority() {
    const { alarm, client } = this.priorityTarget.dataset
    const type = this.formTarget.querySelector("input[name='call[alarm_type]']:checked")
    this.priorityTarget.textContent = this.formTarget.dataset.kind === "client" ? client : type?.dataset.priority ?? alarm
  }

  // #254: Edit of a fact puts its field in its place. The fact hides once it
  // is open, so the focus goes to the field, not to the page.
  edit(event) {
    event.preventDefault()
    const fact = event.currentTarget.closest("details")
    fact.open = true
    fact.querySelector("select, input").focus()
  }

  // A zone outside the range is told at the field; the call is still saved,
  // without it.
  zoned() {
    const { value, dataset: { least, most } } = this.zoneTarget
    const zone = Number(value)
    const wrong = value.trim() !== "" && !(Number.isInteger(zone) && zone >= Number(least) && zone <= Number(most))
    this.zoneErrorTarget.hidden = !wrong
    this.zoneErrorTarget.textContent = this.zoneErrorTarget.dataset.words.replace("%{zone}", value.trim())
    this.zoneTarget.setAttribute("aria-invalid", String(wrong))
  }

  // What the buttons wait for: a site, then for an alarm its type.
  ready() {
    const chosen = this.siteTarget.value !== ""
    const typed = this.formTarget.dataset.kind === "client" ||
      this.formTarget.querySelector("input[name='call[alarm_type]']:checked") !== null
    const waits = !chosen ? "site" : typed ? null : "type"
    for (const button of [ this.sendTarget, this.otherTarget, this.plainTarget ]) button.disabled = waits !== null
    this.whyTarget.hidden = waits === null
    if (waits) this.whyTarget.querySelector("span").textContent = this.whyTarget.dataset[waits]
  }

  firstChoice() {
    return this.formTarget.dataset.kind === "alarm"
      ? this.formTarget.querySelector("input[name='call[alarm_type]']")
      : this.formTarget.querySelector("input[name='call[caller_name]']")
  }
}
