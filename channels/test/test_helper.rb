ENV["RAILS_ENV"] ||= "test"
ENV["VIDEO_PLATFORM_API_BASE_URL"] = "https://video-platform.example/api/v3"
ENV["VIDEO_PLATFORM_PLAYER_BASE_URL"] = "https://player.example/embed"
require_relative "../config/environment"
require "rails/test_help"
require "webauthn/fake_client"

Rails.configuration.x.family_security_enabled = true

module PasskeyTestHelpers
  def register_passkey(user, client: WebAuthn::FakeClient.new("http://localhost"))
    token = InviteCode.issue!(user: user, created_by: nil)
    username = user.username || user.email.split("@").first.gsub(/[^a-z0-9_]/, "_")
    post channels_registration_options_path, params: { invite_token: token, username: username }, as: :json
    assert_response :success
    credential = client.create(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_registration_path, params: { credential: credential }, as: :json
    assert_response :success
    client
  end
end

class ActionDispatch::IntegrationTest
  include PasskeyTestHelpers
end

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end
