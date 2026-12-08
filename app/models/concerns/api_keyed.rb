# USR-04, EXT-01, BR-13: a key that works with the API, of a user or of an
# external system. The key is random and long, so a plain digest is enough to
# find it and nothing to recover it from; it works while its holder is active.
module ApiKeyed
  extend ActiveSupport::Concern

  class_methods do
    def find_by_api_key(key)
      where(active: true).find_by(api_key_digest: api_key_digest(key)) if key.is_a?(String) && key.present?
    end

    def api_key_digest(key) = Digest::SHA256.hexdigest(key)
  end

  # A new key replaces the old one; only its digest is kept.
  def issue_api_key
    SecureRandom.base58(40).tap do |key|
      update!(api_key_digest: self.class.api_key_digest(key), api_key_issued_at: Time.current)
    end
  end
end
