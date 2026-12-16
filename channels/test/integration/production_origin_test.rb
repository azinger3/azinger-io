require "test_helper"

class ProductionOriginTest < ActionDispatch::IntegrationTest
  setup do
    @previous_env = Rails.env
    @previous_cache = Rails.cache
    Rails.env = "production"
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    host! "azinger.io"
    https!
  end

  teardown do
    Rails.env = @previous_env
    Rails.cache = @previous_cache
  end

  test "production pages show family first" do
    [ channels_path, channels_login_path, channels_register_path ].each do |path|
      get path
      assert_response :success
      assert_select ".eyebrow", text: "FAMILY FIRST"
      assert_select ".eyebrow", text: /FAMILY PREVIEW/, count: 0
    end

    [ channels_login_path, channels_register_path ].each do |path|
      get path
      assert_select ".eyebrow", text: "FAMILY FIRST"
      assert_no_match(/Anyone who knows your username/, response.body)
    end
  end

  test "public origin supports registration and family sign-in" do
    parent = User.create!(email: "public@example.invalid", username: "publicparent", display_name: "Parent", admin: true)
    token = InviteCode.issue!(user: parent, created_by: nil)
    post channels_register_path, params: { invite_token: token, username: parent.username }
    assert_redirected_to channels_profiles_path
    delete channels_logout_path
    post channels_login_path, params: { username: parent.username }
    assert_redirected_to channels_profiles_path

    post channels_pin_setup_path, params: { parent_pin: "2480", parent_pin_confirmation: "2480" }
    get channels_watch_path
    assert_response :success
    assert_select ".preview-label", text: "FAMILY FIRST"
    get channels_admin_path
    assert_response :success
    assert_select ".preview-label", text: "FAMILY FIRST"
    assert_select ".admin-page .eyebrow", /FAMILY FIRST/
  end

  test "production rejects other hosts and non-HTTPS requests" do
    get channels_login_path, headers: { "REMOTE_ADDR" => "198.51.100.2" }
    assert_response :success
    host! "other.example"
    get channels_login_path
    assert_response :not_found
    host! "azinger.io"
    https!(false)
    get channels_login_path
    assert_response :not_found
  end

  test "production developer access requires a long configured password" do
    previous_user = ENV["RJVCA_USER"]
    previous_password = ENV["RJVCA_PASS"]
    ENV["RJVCA_USER"] = "test-developer"
    ENV["RJVCA_PASS"] = "a" * 14
    post channels_developer_login_path, params: { username: "test-developer", password: "a" * 14 },
      headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    assert_response :service_unavailable
    assert_match %r{text/html}, response.media_type
    assert_select '[role="alert"]', text: "Developer password must contain at least 15 characters."
    assert_empty DeveloperSession.all
    ENV["RJVCA_PASS"] = "a" * 15
    post channels_developer_login_path, params: { username: "test-developer", password: "a" * 15 }
    assert_redirected_to channels_developer_path
    follow_redirect!
    assert_response :success
    assert_equal 1, DeveloperSession.count
  ensure
    ENV["RJVCA_USER"] = previous_user
    ENV["RJVCA_PASS"] = previous_password
  end

  test "public waitlist and family sign-in requests are limited" do
    10.times do
      post channels_waitlist_path, params: { waitlist_entry: { family_name: "", contact_email: "" } }
      assert_response :unprocessable_entity
    end
    post channels_waitlist_path, params: { waitlist_entry: { family_name: "Test", contact_email: "test@example.invalid" } }
    assert_response :too_many_requests
    post "/channels/request", params: { family_request: { family_name: "Test", contact_email: "test@example.invalid" } }
    assert_response :too_many_requests
    assert_empty WaitlistEntry.all

    30.times do
      post channels_login_path, params: { username: "missing" }
      assert_redirected_to channels_login_path
    end
    post channels_login_path, params: { username: "missing" }
    assert_response :too_many_requests
    assert_match(/Too many attempts/, response.body)
  end

  test "public requests fail closed if the rate limiter is unavailable" do
    Rails.cache = ActiveSupport::Cache::NullStore.new
    post channels_waitlist_path, params: { waitlist_entry: { family_name: "Test", contact_email: "test@example.invalid" } }
    assert_response :service_unavailable
    assert_empty WaitlistEntry.all
  end
end
