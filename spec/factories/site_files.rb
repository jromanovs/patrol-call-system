FactoryBot.define do
  # FIL-01: a picture of a site.
  factory :site_file do
    guarded_site
    caption { "Entrance from the yard" }
    file { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/photo.jpg"), "image/jpeg") }
  end
end
