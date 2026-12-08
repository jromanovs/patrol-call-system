# Premises guarded under a monitoring contract (2.2).
class GuardedSite < ApplicationRecord
  include PhoneNumber

  belongs_to :address
  has_many :calls, dependent: :restrict_with_error
  # FIL-01: its pictures go with a site that is deleted, their files too.
  has_many :site_files, -> { order(:id) }, dependent: :destroy, inverse_of: :guarded_site
  # PRT-07: the partners whose lists hold the site; taken off them when it goes.
  has_many :site_shares, dependent: :destroy
  has_many :partners, through: :site_shares
  after_update_commit :tell_partners

  enum :site_type, { apartment: 0, house: 1, office: 2, shop: 3, warehouse: 4 }, validate: true
  enum :district, { centre: 0, north: 1, south: 2, east: 3, west: 4 }, validate: true
  enum :contract_status, { active: 0, suspended: 1 }, validate: true

  validates :contract_number, presence: true, uniqueness: { case_sensitive: false }, format: { with: /\AC-\d{5}\z/, message: :contract_number }
  # #167: a number of its own; a new or changed number follows the format of
  # the settings, a number given before stays as it is.
  normalizes :number, with: ->(number) { number.strip }
  validates :number, length: { maximum: 20 }, uniqueness: { case_sensitive: false, allow_blank: true, message: :in_use }
  validate :number_in_format, if: -> { new_record? || will_save_change_to_number? }
  # EXT-02: the number the alarm monitoring software knows the site by; none
  # when the software sends no calls for it. A number taken names the site
  # that has it, so that the administrator knows which one to mend.
  normalizes :site_ref, with: ->(ref) { ref.strip.presence }
  validates :site_ref, length: { maximum: 20 }
  validate :site_ref_free, if: -> { site_ref.present? && will_save_change_to_site_ref? }
  validates :name, :client_name, presence: true, length: { in: 2..100 }
  phone_number :keyholder_phone
  validates :contract_start_date, presence: true
  validates :access_notes, length: { maximum: 500 }
  # BR-11 when the address is chosen; BR-12: a site keeps an address that the
  # register marks deleted or erroneous later.
  validate :address_existing, if: -> { new_record? || will_save_change_to_address_id? }

  NAMED = %w[ site_type district contract_status ].freeze
  SORTS = %w[ number contract_number name client_name address contract_start_date ] + NAMED

  # FLT-04, FLT-05, SRT-02: the site list for a text, filters and an order.
  def self.list(text: nil, filters: {}, sort: nil, direction: nil)
    sites = includes(:address).where(filters.to_h.compact_blank.slice(*NAMED))
    sites = sites.matching(text) if text.to_s.strip.length >= 2
    sites.sorted(SORTS.include?(sort) ? sort : "name", direction == "desc" ? :desc : :asc).order(id: :asc)
  end

  # SRT-02: type, district and contract status follow the alphabet of their
  # names, not the order of the enumeration.
  def self.sorted(column, direction)
    case column
    when "address" then joins(:address).order(Address.arel_table[:full_address].public_send(direction))
    when *NAMED
      names = public_send(column.pluralize).keys.sort_by { |value| I18n.t("enums.guarded_site.#{column}.#{value}") }
      in_order_of(column.to_sym, direction == :desc ? names.reverse : names)
    else order(column => direction)
    end
  end

  # FLT-04, #167: number, contract number, name, client or address contain the text,
  # regardless of letter case and Latvian diacritics.
  def self.matching(text)
    pattern = "%#{sanitize_sql_like(text.strip)}%"
    joins(:address).where(<<~SQL.squish, pattern:)
      lower(unaccent(guarded_sites.number || ' ' || guarded_sites.contract_number || ' ' || guarded_sites.name || ' ' ||
        guarded_sites.client_name || ' ' || addresses.full_address)) LIKE lower(unaccent(:pattern))
    SQL
  end

  # #174: a number, a name or an address of which a word starts with the text,
  # regardless of letter case and Latvian diacritics; a number also by its
  # digits alone.
  def self.starting(text)
    pattern = "% #{sanitize_sql_like(text.strip)}%"
    joins(:address).where(<<~SQL.squish, pattern:).order(:number)
      lower(unaccent(' ' || guarded_sites.number || ' ' || guarded_sites.contract_number || ' ' ||
        split_part(guarded_sites.contract_number, '-', 2) ||
        ' ' || guarded_sites.name || ' ' || replace(addresses.full_address, ',', ' '))) LIKE lower(unaccent(:pattern))
    SQL
  end

  # EXT-02: the site of a number of the monitoring software, in any letter case.
  def self.find_by_ref(ref)
    find_by("lower(site_ref) = lower(?)", ref.strip) if ref.is_a?(String) && ref.strip.present?
  end

  def label = "#{number} #{name}"

  # PRT-07: a change of a site on a partner's list follows it there.
  def tell_partners = partners.select(&:site_list?).each { |partner| partner.tell_site(self) }

  # DEL-02: why a site with calls stays (BR-9).
  def kept_reason = I18n.t("models.guarded_site.kept_by_calls", count: calls.count)

  private

  def site_ref_free
    other = self.class.where.not(id:).find_by_ref(site_ref)
    errors.add(:site_ref, :taken_by, site: other.name) if other
  end

  def number_in_format
    setting = Setting.current
    if number.blank? then errors.add(:number, :required, rule: setting.site_number_words)
    elsif !setting.site_number_pattern.match?(number) then errors.add(:number, :not_fitting, rule: setting.site_number_words)
    end
  end

  def address_existing
    errors.add(:address, :not_existing) if address && !address.existing?
  end
end
