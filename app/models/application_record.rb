class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # #182: nothing keeps the record from a deletion: no record of a link that
  # restricts it (dependent: :restrict_with_error) is there.
  def deletable?
    self.class.reflect_on_all_associations(:has_many)
        .select { |link| link.options[:dependent] == :restrict_with_error }
        .none? { |link| public_send(link.name).exists? }
  end
end
