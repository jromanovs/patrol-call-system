# #285: the pictures a partner gave with a site of its list go to the same
# people as the pictures of a site of ours (FIL-01, BR-13); the site itself
# is the partner's to change (PRT-07).
class PartnerSitePolicy < ApplicationPolicy
  def see_pictures? = GuardedSitePolicy.new(user, record).see_pictures?
end
