require "rails_helper"

# UPD-13: two acknowledgements of one call that meet. The threads need their
# own committed records, so this group runs without the transaction of every
# example and cleans up after itself.
RSpec.describe SosCall, "#acknowledge" do
  self.use_transactional_tests = false

  let!(:call) { create(:sos_call, raised_by: create(:patrol_car, call_sign: "P-79")) }
  let!(:first) { create(:user) }
  let!(:second) { create(:user) }

  after do
    call.delete
    call.raised_by.destroy
    [ first, second ].each(&:delete)
  end

  def in_thread(&) = Thread.new { ActiveRecord::Base.connection_pool.with_connection(&) }

  # Acknowledges the call and keeps the change unsaved until released.
  def acknowledging(acknowledged, release)
    in_thread do
      Call.transaction do
        described_class.find(call.id).acknowledge(first)
        acknowledged.count_down
        release.wait(5)
      end
    end
  end

  it "keeps the first while the second waits for it to be saved", :aggregate_failures do
    acknowledged = Concurrent::CountDownLatch.new(1)
    release = Concurrent::CountDownLatch.new(1)
    earlier = acknowledging(acknowledged, release)
    acknowledged.wait(5)
    later = in_thread { described_class.find(call.id).acknowledge(second) }
    # The second has loaded the call as not acknowledged and waits for it.
    sleep 0.3
    release.count_down
    earlier.join

    expect(later.value).to be(true)
    expect(call.reload.acknowledged_by).to eq(first)
  end
end
