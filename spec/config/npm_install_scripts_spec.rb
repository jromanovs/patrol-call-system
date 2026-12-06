require "rails_helper"

# #171: npm 11 runs no install script of a dependency that package.json does
# not allow, and warns about each such script at every install. The script of
# @parcel/watcher builds it from source only when asked to; the prebuilt
# watcher of each system serves `sass --watch`. The package file says so.
RSpec.describe "NpmInstallScripts" do
  it "denies the install script of @parcel/watcher by name, so that npm has nothing to warn about" do
    package = JSON.parse(Rails.root.join("package.json").read)

    expect(package["allowScripts"]).to eq("@parcel/watcher" => false)
  end
end
