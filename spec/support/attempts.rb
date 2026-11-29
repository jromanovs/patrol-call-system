# The limits of attempts (BR-16) count in ApplicationController::ATTEMPTS,
# which the tests keep in the memory of the process: every example starts
# with no attempt counted.
RSpec.configure do |config|
  config.before(type: :request) { ApplicationController::ATTEMPTS.clear }
end
