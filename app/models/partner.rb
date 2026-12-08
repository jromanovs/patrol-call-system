# PRT-01: another security company the installation exchanges calls with, in
# an installation of its own. Each installation issues the other a key and a
# signing secret (PRT-05); the rules say what is given and what is returned.
class Partner < ApplicationRecord
  SHARED = %w[ zone site_name site_number access_notes keyholder_phone site_files description_and_caller client_name
               contract_number company_and_dispatcher ].freeze
  RETURNED = %w[ call_sign crew_note step_positions track photos crew_names forwarded_to ].freeze
  STATES = %w[ active inactive ].freeze
  # PRT-09: what this side requires, and the field the other side must return for it.
  REQUIRED = { "requires_arrival_position" => "step_positions", "requires_photo" => "photos" }.freeze
  # PRT-04: what the partner is told of our rules about it.
  RULES = %w[ accepts_calls returned_fields requires_arrival_position requires_photo shared_fields ].freeze

  enum :cooperation, { site_list: 0, on_occurrence: 1 }, default: :on_occurrence, validate: true

  has_many :site_shares, dependent: :restrict_with_exception
  has_many :listed_sites, -> { order(:number) }, through: :site_shares, source: :guarded_site
  has_many :partner_sites, dependent: :restrict_with_exception
  has_many :outbound_events, dependent: :restrict_with_exception
  has_many :exchange_records, dependent: :restrict_with_exception
  has_many :handovers, dependent: :restrict_with_exception
  # BR-9: a partner that exchanged with us stays; it is made inactive instead.
  before_destroy :never_exchanged, prepend: true

  # PRT-05: the key and secret its installation issued for us, typed once.
  attribute :outbound_key_given, :string
  attribute :outbound_secret_given, :string

  normalizes :name, :registration_number, :base_url, with: ->(value) { value.strip }
  normalizes :cities, with: ->(cities) { cities.map(&:strip).compact_blank }
  validates :name, presence: true, length: { in: 2..100 }, uniqueness: { case_sensitive: false }
  validates :registration_number, format: { with: /\A\d{11}\z/, message: :eleven_digits }, uniqueness: true
  validates :base_url, presence: true, https_address: true
  validates :accept_minutes, :arrival_minutes, :completion_minutes, numericality: { only_integer: true, in: 1..1440 }, allow_nil: true
  validates :sites_kept_months, numericality: { only_integer: true, in: 0..120 }
  validate { errors.add(:shared_fields, :inclusion) unless (shared_fields - SHARED).empty? }
  validate { errors.add(:returned_fields, :inclusion) unless (returned_fields - RETURNED).empty? }
  validates :outbound_secret_given, format: { with: %r{\Awhsec_[A-Za-z0-9+/]{32,}={0,2}\z}, message: :whsec }, allow_blank: true

  before_save :seal_given
  before_save -> { self.inactive_since = (Time.current unless active) }, if: :will_save_change_to_active?
  after_update_commit :tell_rules, if: -> { RULES.any? { |rule| saved_change_to_attribute?(rule) } || saved_change_to_outbound_entered_at? }
  after_update_commit :tell_sites_again, if: :saved_change_to_shared_fields?

  # PRT-01: the partners by name, for a text of 2 characters or more and a state.
  def self.list(text: nil, state: nil)
    partners = order(:name)
    partners = partners.where(active: state == "active") if STATES.include?(state)
    if text.to_s.strip.length >= 2
      pattern = "%#{sanitize_sql_like(text.strip)}%"
      partners = partners.where("name ILIKE :pattern OR registration_number LIKE :pattern", pattern:)
    end
    partners
  end

  # HND-01, HND-02: the partners a call may be handed over to, each with
  # why: not one that holds a live handover of the call, nor the one the
  # call came from.
  def self.offered_for(call)
    taken = call.handovers.live.pluck(:partner_id)
    where(active: true).where.not(id: taken).order(:name).select(&:ready?).filter_map do |partner|
      why = partner.why_offered(call)
      [ partner, why ] if why
    end
  end

  # PRT-05, PRT-06: the active partner a key belongs to, and whether the key
  # is its current one or the one a new key replaced.
  def self.by_key(key)
    return unless key.is_a?(String) && key.present?

    digest = Digest::SHA256.hexdigest(key)
    current = where(active: true).find_by(inbound_key_digest: digest)
    return [ current, :current ] if current

    previous = where(active: true).find_by(previous_inbound_key_digest: digest)
    [ previous, :previous ] if previous
  end

  # PRT-06: a new key and secret; the ones replaced stay valid until the
  # partner's first message with the new ones.
  def issue_key
    key = SecureRandom.base58(40)
    update!(previous_inbound_key_digest: inbound_key_digest, previous_inbound_secret_seed: inbound_secret_seed,
            inbound_key_digest: Digest::SHA256.hexdigest(key), inbound_key_issued_at: Time.current,
            inbound_secret_seed: SecureRandom.base58(32))
    [ key, inbound_secret ]
  end

  # EVT-02: worked out as the secret of an external system is.
  def inbound_secret(which = :current)
    seed = which == :current ? inbound_secret_seed : previous_inbound_secret_seed
    seed && "whsec_#{Base64.strict_encode64(Rails.application.key_generator.generate_key("partner #{seed}", 32))}"
  end

  # PRT-06: a message with the new key ends the old one.
  def taken_with(which)
    attributes = { last_message_at: Time.current }
    attributes.merge!(previous_inbound_key_digest: nil, previous_inbound_secret_seed: nil) if which == :current
    update_columns(attributes)
  end

  def outbound_key = SealedText.open(outbound_key_sealed)

  def outbound_secret = SealedText.open(outbound_secret_sealed)

  # The exchange works once the partner's key for us is entered.
  def ready? = active? && outbound_key_sealed.present? && outbound_secret_sealed.present?

  def message_url = "#{base_url.delete_suffix('/')}/exchange/v1/messages"

  # PRT-09: what one side requires and the other does not return, both ways.
  def mismatches
    return [] if their_rules.blank?

    theirs = Array(their_rules["returned_fields"])
    ours = REQUIRED.filter_map { |rule, field| I18n.t("models.partner.we_require.#{rule}") if self[rule] && !theirs.include?(field) }
    ours + REQUIRED.filter_map do |rule, field|
      I18n.t("models.partner.it_requires.#{rule}") if their_rules[rule] && !returned_fields.include?(field)
    end
  end

  def kept_reason = I18n.t("models.partner.kept")

  # HND-01: by site list, the site is on its list; by occurrence, its city is
  # among the partner's cities, or the partner takes any.
  def why_offered(call)
    site = call.guarded_site
    return (I18n.t("models.partner.offered.on_list") if site && site_shares.exists?(guarded_site: site)) if site_list?
    return I18n.t("models.partner.offered.any") if cities.empty?

    address = (site&.address&.full_address || call.place_detail).to_s.downcase
    city = cities.find { |each| address.include?(each.downcase) }
    I18n.t("models.partner.offered.city", city:) if city
  end

  # PRT-07: a site of its list, or one taken off it, told to its installation.
  def tell_site(site) = tell("site.shared", site_message(site))

  def tell_withdrawn(site) = tell("site.withdrawn", { "site_ref" => site.number })

  # PRT-05: a message to its installation, sent once the exchange works.
  def tell(kind, body)
    outbound_events.create!(kind:, body:) if ready?
  end

  # BR-27: the fields of a site the ticks give: its name and type, its number
  # to be seen, its notes, the key holder, the client and the contract.
  def detail_keys
    keys = (%w[ access_notes keyholder_phone client_name contract_number ] & shared_fields)
    keys += %w[ name site_type ] if shared_fields.include?("site_name")
    keys << "number" if shared_fields.include?("site_number")
    keys
  end

  def details_of(site) = site.slice(*(PartnerSite::DETAILS & detail_keys)).to_h

  private

  def tell_rules = tell("partner.rules", slice(*RULES))

  # Read again: the list may have been loaded before a site was put on it.
  def tell_sites_again = listed_sites.reload.each { |site| tell_site(site) }

  # BR-27: the address and coordinates always, and the number of the site as
  # the reference its installation matches the site by; the number to be seen
  # there and the rest as the ticks say.
  def site_message(site)
    message = { "site_ref" => site.number, "address_text" => site.address.full_address, "latitude" => site.address.latitude.to_s,
                "longitude" => site.address.longitude.to_s, "details" => details_of(site) }
    # Read again: the site may hold a list of its pictures loaded before a new one.
    message["pictures"] = SiteFile.where(guarded_site: site).order(:id).map { |picture| picture_message(picture) } if shared_fields.include?("site_files")
    message
  end

  def picture_message(picture)
    { "caption" => picture.caption, "content_type" => picture.file.content_type, "data" => Base64.strict_encode64(picture.file.download) }
  end

  def seal_given
    if outbound_key_given.present?
      self.outbound_key_sealed = SealedText.seal(outbound_key_given.strip)
      self.outbound_entered_at = Time.current
    end
    self.outbound_secret_sealed = SealedText.seal(outbound_secret_given.strip) if outbound_secret_given.present?
  end

  def never_exchanged
    return unless [ site_shares, partner_sites, outbound_events, exchange_records, handovers ].any?(&:exists?)

    errors.add(:base, kept_reason)
    throw :abort
  end
end
