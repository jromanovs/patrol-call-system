import { Controller } from "@hotwired/stimulus"

// UPD-05: in the changes of an alarm call, choosing an alarm type sets the
// priority to its BR-2 default.
export default class extends Controller {
  static targets = ["priority", "alarmType"]
  static values = { priorities: Object }

  alarmTypeChanged() {
    this.priorityTarget.value = this.alarmDefault()
  }

  alarmDefault() {
    return this.prioritiesValue[this.alarmTypeTarget.value] ?? ""
  }
}
