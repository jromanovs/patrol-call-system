# CRW-10, BR-19: a photo the crew took on site of a call, its file kept by
# Active Storage; its time is when it reached the server.
class CallPhoto < ApplicationRecord
  include KindByContent

  EXTENSIONS = { "image/jpeg" => ".jpg", "image/png" => ".png", "image/webp" => ".webp" }.freeze
  TYPES = EXTENSIONS.keys.freeze
  LIMIT = 5.megabytes

  belongs_to :call
  # HND-10: a copy of a partner's photo came with a handover, not from a crew of ours.
  belongs_to :user, optional: true
  belongs_to :handover, optional: true
  has_one_attached :image

  validate :photo_image
  validate { errors.add(:base, :one_source) unless user.nil? ^ handover.nil? }

  # HND-10: a photo of a crew of ours on a call taken from a partner goes
  # back to it as a copy, by the rule.
  after_create_commit -> { call.handover_taken&.tell_photo(self) }, if: -> { user && call.from_partner? }

  # Why a file is refused as a photo, also one too large to be read.
  def self.refusal = I18n.t("activerecord.errors.models.call_photo.not_a_photo")

  # The name a photo is sent under ends as its checked kind, whatever the
  # phone called it.
  def extension = EXTENSIONS.fetch(image.content_type)

  # Who took it: the crew user, or the partner a copy came from.
  def author = user&.name || handover.partner.name

  private

  def photo_image
    errors.add(:base, :not_a_photo) unless image.attached? && image.byte_size <= LIMIT && kind_of(:image).in?(TYPES)
  end
end
