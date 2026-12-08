require "rails_helper"

RSpec.describe "Factories" do
  # UPD-09: Help given is for a crew's SOS only, and an SOS has outcomes of
  # its own; the traits made from the outcomes cannot all fit every call.
  # #178: the outcome a crew reports has the same names and the same rule, so
  # each of those traits comes twice. #143: a crew's SOS is critical at any
  # time, so the traits of the other priorities do not fit it. BR-24: a crew's
  # SOS comes from the crew, and no other call does. EXT-02: a call of the
  # origin system has its system and its number of the alarm, which the trait
  # of the origin alone does not give; the trait from_system does.
  let(:of_another_kind) do
    (%w[ alarm_call+help_given client_call+help_given sos_call+intrusion_confirmed sos_call+fire_confirmed
         sos_call+technical_fault ] * 2) + %w[ sos_call+low sos_call+normal sos_call+high ] +
      %w[ alarm_call+crew client_call+crew sos_call+user sos_call+system sos_call+partner alarm_call+system client_call+system ]
  end

  it "builds every factory and trait into a valid record, but an outcome of another kind of call" do
    expect { FactoryBot.lint(traits: true) }.to raise_error(FactoryBot::InvalidFactoryError) { |error|
      expect(error.message.scan(/^\* (\S+) - /).flatten).to match_array(of_another_kind)
    }
  end
end
