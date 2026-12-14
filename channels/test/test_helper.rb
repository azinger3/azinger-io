ENV["RAILS_ENV"] ||= "test"
ENV["VIDEO_PLATFORM_API_BASE_URL"] = "https://video-platform.example/api/v3"
ENV["VIDEO_PLATFORM_PLAYER_BASE_URL"] = "https://player.example/embed"
require_relative "../config/environment"
require "rails/test_help"
module FamilyAccessTestHelpers
  def register_family(user)
    token = InviteCode.issue!(user: user, created_by: nil)
    username = user.username || user.email.split("@").first.gsub(/[^a-z0-9_]/, "_")
    post channels_register_path, params: { invite_token: token, username: username }
    assert_redirected_to channels_profiles_path
  end
end

class ActionDispatch::IntegrationTest
  include FamilyAccessTestHelpers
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
