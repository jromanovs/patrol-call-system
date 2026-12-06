# TRK-05, #199: what the administrator sets for the whole system; one row.
class Setting < ApplicationRecord
  # BR-20, BR-23: a period runs this many months at least and at most; the
  # upper end is only what a date can still count.
  MONTHS = 3..1200
  # The columns that hold the months of a period.
  PERIODS = %i[ position_months call_months ].freeze
  # #199: after how many minutes a call that waits for a car is marked, at
  # least and at most; the columns of the warning and of the overdue.
  MINUTES = 1..240
  WAITS = %i[ warn_minutes overdue_minutes ].freeze
  # #167: the mask of the number of a site: 9 a figure, A a letter, and the
  # separators hyphen, dot, slash and space for themselves; the database
  # holds the same rule. A regular expression is not taken from the user.
  MASK = %r{\A[9A./ -]{1,20}\z}

  # #178: who closes a call: the dispatcher on the report of the crew, or the
  # crew itself.
  enum :closer, { dispatcher: 0, crew: 1 }, validate: true, prefix: :closed_by

  # A refusal is whole as it stands and is shown beside its own field.
  validate { within(PERIODS, MONTHS, :months) }
  validate { within(WAITS, MINUTES, :minutes) }
  validate :overdue_after_warning
  validates :site_number_mask, format: { with: MASK, message: :mask }
  validates :site_number_hint, length: { maximum: 100 }

  # One row, by the index settings_one_row: a request that lost the race to
  # create it takes the winner's. The attempt has a transaction of its own, so
  # that its refusal ends no transaction around it.
  def self.current
    first || transaction(requires_new: true) { create! }
  rescue ActiveRecord::RecordNotUnique
    first!
  end

  # BR-20: the period as a length of time.
  def kept = position_months.months

  def shorter?(months) = months.to_i < position_months_in_database

  # BR-23: the first day whose calls are still kept; a call received before
  # it can be deleted.
  def calls_kept_from = Time.zone.today << call_months

  # #167: a number fits the mask when it has its length and every sign fits
  # its place.
  def site_number_pattern
    signs = site_number_mask.chars.map { |sign| { "9" => "\\d", "A" => "\\p{L}" }.fetch(sign) { Regexp.escape(sign) } }
    Regexp.new("\\A#{signs.join}\\z")
  end

  # The format in words: the administrator's own, or the mask told.
  def site_number_words
    site_number_hint.presence || I18n.t("settings.site_number.told", count: site_number_mask.length, mask: site_number_mask)
  end

  private

  # Whole numbers only: a fraction or a word is refused, not rounded.
  def within(columns, range, unit)
    columns.each do |column|
      whole = Integer(public_send(:"#{column}_before_type_cast").to_s, 10, exception: false)
      if whole.nil? || whole < range.min then errors.add(column, :below_least, unit => range.min)
      elsif whole > range.max then errors.add(column, :above_most, unit => range.max)
      end
    end
  end

  def overdue_after_warning
    return if WAITS.any? { |column| errors.include?(column) } || overdue_minutes > warn_minutes

    errors.add(:overdue_minutes, :not_after_warning, minutes: warn_minutes)
  end
end
