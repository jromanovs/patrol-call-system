require "rails_helper"

# #173: the application makes no variants of images; photos and pictures are
# sent as they are kept (4.4). Rails is told so, and does not warn at every
# start that the gem for variants is missing.
RSpec.describe ActiveStorage do
  it "makes no variants of images" do
    expect([ Rails.application.config.active_storage.variant_processor, described_class.variant_processor ])
      .to eq(%i[ disabled disabled ])
  end
end
