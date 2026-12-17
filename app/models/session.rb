class Session < ApplicationRecord
  # #322: the browser and the system a session was signed in on, by the words
  # of its user agent; the first that matches names it. Edge, Opera and
  # Samsung Internet carry the words of Chrome too, Chrome those of Safari,
  # Android those of Linux, and iOS those of macOS.
  BROWSERS = { "samsung" => /SamsungBrowser/, "edge" => %r{Edg(?:A|iOS)?/}, "opera" => %r{OPR/|OPiOS},
               "firefox" => %r{Firefox/|FxiOS}, "chrome" => %r{Chrome/|CriOS}, "safari" => %r{Safari/} }.freeze
  SYSTEMS = { "chromeos" => /CrOS/, "ios" => /iPhone|iPad|iPod/, "android" => /Android/, "windows" => /Windows/,
              "macos" => /Macintosh/, "linux" => /Linux/ }.freeze
  PHONES = %w[ ios android ].freeze

  belongs_to :user
  # CRW-05: the notices on a phone end with the sign-in on it.
  has_many :push_subscriptions, dependent: :delete_all

  # BR-13: an inactive user is signed out of pages and of the live connection.
  scope :of_active_users, -> { joins(:user).merge(User.where(active: true)) }

  # #322: a page open in the browser of the session receives nothing more,
  # however the session ends: its live connection is closed, and refused
  # when it comes again.
  after_destroy_commit { ActionCable.server.remote_connections.where(current_session: self).disconnect(reconnect: false) }

  def browser = named_by(BROWSERS)

  def operating_system = named_by(SYSTEMS)

  def phone? = operating_system.in?(PHONES)

  # #322: the last use the list of the devices shows; refreshed at most once
  # an hour, so that a page does not write to the database on every request.
  def mark_used
    touch if updated_at.before?(1.hour.ago)
  end

  private

  def named_by(names) = names.find { |_, words| user_agent.to_s.match?(words) }&.first || "unknown"
end
