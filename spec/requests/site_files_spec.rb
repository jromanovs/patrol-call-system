require "rails_helper"

RSpec.describe "Pictures of a site (FIL-01, FIL-02)" do
  include_context "without the seeded records"

  let(:site) { create(:guarded_site, name: "Demo Shop 14") }
  let(:car) { create(:patrol_car, call_sign: "P-12") }
  let(:crew) { create(:user, :crew, patrol_car: car) }

  def upload(name, type) = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files", name), type)

  def panel = response.parsed_body.at_css("#thing-panel")

  def captions(scope) = scope.css(".site-pictures figcaption").map { |caption| caption.text.squish }

  context "when signed in as a dispatcher" do
    before { sign_in_as(create(:user)) }

    it "adds a picture with its caption, shown in the panel of the site", :aggregate_failures do
      post guarded_site_pictures_path(site), params: { site_file: { file: upload("photo.jpg", "image/jpeg"), caption: "Entrance from the yard" } }

      expect(response).to redirect_to(guarded_site_path(site))
      expect(flash[:notice]).to eq("Picture added")
      follow_redirect!
      expect(panel.at_css(".site-pictures h3").text.squish).to eq("Pictures: 1")
      expect(captions(panel)).to eq([ "Entrance from the yard" ])
      expect(panel.at_css(".site-pictures img")["src"]).to eq(guarded_site_picture_path(site, SiteFile.sole))
    end

    it "refuses a PDF with the message of a photo of a call, and keeps nothing (FIL-02)", :aggregate_failures do
      pdf = Rack::Test::UploadedFile.new(StringIO.new("%PDF-1.4 a plan"), "application/pdf", original_filename: "plan.pdf")
      post guarded_site_pictures_path(site), params: { site_file: { file: pdf } }

      expect(response).to redirect_to(guarded_site_path(site))
      expect(flash[:alert]).to eq("Photo must be a JPEG, PNG or WebP image of at most 5 MB")
      expect(SiteFile.count).to eq(0)
    end

    it "refuses no file at all, and a caption over 100 characters", :aggregate_failures do
      post guarded_site_pictures_path(site), params: { site_file: { caption: "Gate" } }
      expect(flash[:alert]).to eq("Photo must be a JPEG, PNG or WebP image of at most 5 MB")

      post guarded_site_pictures_path(site), params: { site_file: { file: upload("photo.png", "image/png"), caption: "a" * 101 } }
      expect(flash[:alert]).to eq("Caption is too long (maximum is 100 characters)")
      expect(SiteFile.count).to eq(0)
    end

    it "gives the file of a picture, and deletes a picture", :aggregate_failures do
      picture = create(:site_file, guarded_site: site)
      get guarded_site_picture_path(site, picture)
      expect([ response.status, response.media_type ]).to eq([ 200, "image/jpeg" ])

      delete guarded_site_picture_path(site, picture)
      expect(response).to redirect_to(guarded_site_path(site))
      expect(SiteFile.count).to eq(0)
    end

    it "says in the panel what a picture may be, and offers to add one when there is none" do
      get guarded_site_path(site)

      expect(panel.at_css(".site-pictures form").text.squish).to include("JPEG, PNG or WebP, up to 5 MB", "Add a picture")
    end

    it "shows the pictures of the site in the panel of a call for it" do
      create(:site_file, guarded_site: site, caption: "Approach scheme")
      call = create(:alarm_call, guarded_site: site)
      get calls_path(call: call.id)

      expect(captions(response.parsed_body.at_css("#call-panel"))).to eq([ "Approach scheme" ])
    end
  end

  context "when signed in as a crew" do
    let!(:picture) { create(:site_file, guarded_site: site, caption: "Entrance from the yard") }

    before { sign_in_as(crew) }

    it "sees the pictures of the site of its call on its screen, and gets their files", :aggregate_failures do
      call = create(:alarm_call, guarded_site: site)
      CallStep.new(call, create(:user)).dispatch(car)
      get crew_path

      expect(captions(response.parsed_body)).to eq([ "Entrance from the yard" ])
      get guarded_site_picture_path(site, picture)
      expect(response).to have_http_status(:ok)
    end

    it "gets no picture of a site it has no call for, and adds none", :aggregate_failures do
      get guarded_site_picture_path(site, picture)
      expect(response).to redirect_to(crew_path)

      post guarded_site_pictures_path(site), params: { site_file: { file: upload("photo.jpg", "image/jpeg") } }
      expect(SiteFile.count).to eq(1)
    end
  end
end
