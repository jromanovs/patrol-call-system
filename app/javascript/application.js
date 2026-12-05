// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import "altcha"

// #174: a call registered in the column of the board opens the board anew,
// by a visit, with its message.
Turbo.StreamActions.visit = function () {
  Turbo.visit(this.getAttribute("location"))
}
