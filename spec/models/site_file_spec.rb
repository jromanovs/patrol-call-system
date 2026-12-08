require "rails_helper"

RSpec.describe SiteFile do
  include_context "without the seeded records"

  def picture(name, type = "image/jpeg") = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files", name), type)

  it "takes a JPEG, a PNG and a WebP image (FIL-01)" do
    pictures = [ [ "photo.jpg", "image/jpeg" ], [ "photo.png", "image/png" ], [ "photo.webp", "image/webp" ] ]

    expect(pictures.map { |name, type| build(:site_file, file: picture(name, type)).valid? }).to eq([ true, true, true ])
  end

  it "refuses any other file, also one named as an image, with the message of a photo of a call (FIL-02)", :aggregate_failures do
    [ picture("photo.gif", "image/gif"), picture("note.txt", "image/jpeg"),
      Rack::Test::UploadedFile.new(StringIO.new("%PDF-1.4 a plan of the site"), "application/pdf", original_filename: "plan.pdf") ]
      .each do |file|
        site_file = build(:site_file, file:)
        expect(site_file).not_to be_valid
        expect(site_file.errors.full_messages).to eq([ CallPhoto.refusal ])
      end
  end

  it "refuses an image over 5 MB (FIL-02)" do
    large = File.binread(Rails.root.join("spec/fixtures/files/photo.jpg")) + ("\0" * 5.megabytes)
    site_file = build(:site_file, file: Rack::Test::UploadedFile.new(StringIO.new(large), "image/jpeg", original_filename: "large.jpg"))

    expect(site_file.tap(&:validate).errors.full_messages).to eq([ CallPhoto.refusal ])
  end

  it "needs a file, and takes a caption of 100 characters at most", :aggregate_failures do
    expect(build(:site_file, file: nil)).not_to be_valid
    expect(build(:site_file, caption: "a" * 100)).to be_valid
    expect(build(:site_file, caption: "a" * 101).tap(&:validate).errors.full_messages)
      .to eq([ "Caption is too long (maximum is 100 characters)" ])
  end

  it "goes with its site" do
    site = create(:site_file).guarded_site

    expect { site.destroy }.to change(described_class, :count).by(-1)
  end
end
