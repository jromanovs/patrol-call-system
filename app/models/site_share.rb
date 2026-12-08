# PRT-07: a site of ours on the list given to a partner of the cooperation by
# site list. Put on the list, it is sent to the partner's installation; taken
# off, it becomes inactive there.
class SiteShare < ApplicationRecord
  belongs_to :guarded_site
  belongs_to :partner

  validates :guarded_site_id, uniqueness: { scope: :partner_id }

  after_create_commit -> { partner.tell_site(guarded_site) }
  after_destroy_commit -> { partner.tell_withdrawn(guarded_site) }
end
