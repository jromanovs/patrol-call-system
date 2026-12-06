require "rails_helper"

# #143: a crew's SOS is critical at any time (BR-21). Its form tells the
# priority as a fact, without a list, and another priority is refused at the
# field, from the page and by the API.
RSpec.describe "The priority of a crew's SOS" do
  include_context "without the seeded records"

  let(:dispatcher) { create(:user) }
  let(:call) { create(:sos_call) }

  %w[ en lv ru ].each do |locale|
    it "is told as a fact in the form of the call, without a list, in #{locale}", :aggregate_failures do
      sign_in_as(create(:user, locale:))
      get edit_call_path(call)
      form = response.parsed_body.at_css("main form")

      expect(form.at_css("select#call_priority")).to be_nil
      expect(form.at_css("span#call_priority").text.squish)
        .to eq("#{I18n.t('enums.call.priority.critical', locale:)} #{I18n.t('calls.form.sos_priority', locale:)}")
    end
  end

  it "is told in the words of the priority labels", :aggregate_failures do
    sign_in_as(dispatcher)
    get edit_call_path(call)

    expect(response.parsed_body.at_css("span#call_priority").text.squish).to eq("Critical A crew's SOS is always critical")
    expect(response.parsed_body.at_css("span#call_priority .priority-label.priority-critical")).to be_present
  end

  it "refuses another priority at the field, from the page and by the API", :aggregate_failures do
    sign_in_as(dispatcher)
    patch call_path(call), params: { call: { priority: "high", description: "Gate 2" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.at_css("#call_priority_error").text).to eq("Priority is always critical for a crew's SOS")
    # The link of the summary of errors leads to the priority told, which takes the focus.
    link = response.parsed_body.at_css(".error-summary a")["href"]
    target = response.parsed_body.at_css("main form #{link}")
    expect([ target&.name, target&.[]("tabindex") ]).to eq([ "span", "-1" ])

    body = api_send(:patch, api_v1_call_path(call), user: dispatcher, body: { priority: "low" })
    expect([ response.status, body["errors"] ]).to eq([ 422, { "priority" => [ "Priority is always critical for a crew's SOS" ] } ])
    expect(call.reload.priority).to eq("critical")
  end

  it "keeps the list of priorities in the form of the other calls" do
    sign_in_as(dispatcher)
    get edit_call_path(create(:alarm_call))

    expect(response.parsed_body.at_css("main form select#call_priority")).to be_present
  end
end
