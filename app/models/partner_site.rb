# PRT-07, BR-32: a site a partner gave us, kept apart from our own sites,
# with the fields and pictures the partner's rules give.
class PartnerSite < ApplicationRecord
  # The fields of a site a partner may give.
  DETAILS = %w[ name site_type number access_notes keyholder_phone client_name contract_number ].freeze

  belongs_to :partner
  has_many :site_files, -> { order(:id) }, dependent: :destroy, inverse_of: :partner_site

  validates :site_ref, presence: true, length: { in: 1..20 }, uniqueness: { scope: :partner_id }
  validates :address_text, :latitude, :longitude, :received_at, presence: true

  # PRT-07: the site as the partner's message gives it, its pictures replaced
  # by those that came; a picture that is no photo is left out.
  def self.receive(partner, data)
    site = partner.partner_sites.find_or_initialize_by(site_ref: data["site_ref"].to_s)
    site.update!(address_text: data["address_text"], latitude: data["latitude"], longitude: data["longitude"], active: true,
                 details: data["details"].to_h.slice(*DETAILS), received_at: Time.current)
    site.take_pictures(data["pictures"]) if data.key?("pictures")
    site
  end

  # PRT-08, BR-32: the sites of a partner inactive for longer than it keeps them.
  def self.prune
    joins(:partner).where(partners: { active: false })
                   .where("partners.inactive_since <= now() - make_interval(months => partners.sites_kept_months)")
                   .find_each(&:destroy!)
  end

  def take_pictures(pictures)
    transaction do
      site_files.destroy_all
      Array(pictures).each do |picture|
        file = { io: StringIO.new(Base64.strict_decode64(picture["data"].to_s)), filename: "picture",
                 content_type: picture["content_type"] }
        site_files.new(caption: picture["caption"], file:).tap { |site_file| site_file.save if site_file.valid? }
      end
    end
  end
end
