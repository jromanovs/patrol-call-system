require "rails_helper"

# #244: Register call on the screen Calls opens the form of the board's column,
# where a site is found while it is typed; no page offers the list of all
# sites any more.
RSpec.describe "Register call from the screen Calls" do
  include_context "without the seeded records"

  before { sign_in_as(create(:user)) }

  it "leads from Calls to the board with the form open in its column", :aggregate_failures do
    get calls_path
    expect(response.parsed_body.at_css("main a.button", text: "Register call")["href"]).to eq(root_path(register: 1))

    # #316: the form comes in the first answer, not by a second request of
    # its frame after the column was drawn.
    get root_path(register: 1)
    frame = response.parsed_body.at_css("turbo-frame#register")
    expect([ frame["src"], frame.css("#register-form [role=combobox]").size, frame.css(".column-lead").size ]).to eq([ nil, 1, 0 ])
  end

  it "leads the address of the form, asked as a page, to the board with the form open" do
    get new_call_path

    expect(response).to redirect_to(root_path(register: 1))
  end

  it "offers no list of all the sites on any page of a call" do
    create(:guarded_site, name: "Warehouse North")
    get new_call_path, headers: { "Turbo-Frame" => "register" }

    expect(response.parsed_body.css("select#call_guarded_site_id")).to be_empty
  end
end
