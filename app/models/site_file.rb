# FIL-01: a picture of a site, a photo of the entrance or an approach scheme,
# its file kept by Active Storage and checked as a photo of a call is.
class SiteFile < ApplicationRecord
  include KindByContent

  belongs_to :guarded_site
  has_one_attached :file

  validates :caption, length: { maximum: 100 }
  validate :picture_file

  # The name a picture is sent under ends as its checked kind.
  def extension = CallPhoto::EXTENSIONS.fetch(file.content_type)

  private

  # FIL-02: what is no photo of a call is no picture of a site either.
  def picture_file
    return if file.attached? && file.byte_size <= CallPhoto::LIMIT && kind_of(:file).in?(CallPhoto::TYPES)

    errors.add(:base, CallPhoto.refusal)
  end
end
