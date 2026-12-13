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

    previous_security = Rails.configuration.x.family_security_enabled
    Rails.configuration.x.family_security_enabled = false
    [ channels_login_path, channels_register_path ].each do |path|
      get path
      assert_select ".eyebrow", text: "FAMILY FIRST"
      assert_no_match(/Anyone who knows your username/, response.body)
    end
  ensure
    Rails.configuration.x.family_security_enabled = previous_security unless previous_security.nil?
  end

  test "public origin accepts passkeys and rejects a different origin" do
    parent = User.create!(email: "public@example.invalid", username: "publicparent", display_name: "Parent", admin: true)
    token = InviteCode.issue!(user: parent, created_by: nil)
    post channels_registration_options_path, params: { invite_token: token }, as: :json
    assert_response :success
    assert_equal "azinger.io", response.parsed_body.fetch("rp").fetch("id")
    client = WebAuthn::FakeClient.new("https://azinger.io")
    credential = client.create(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_registration_path, params: { credential: credential }, as: :json
    assert_response :success
    delete channels_logout_path
    post channels_login_options_path, params: { username: parent.username }, as: :json
    assertion = client.get(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_passkey_login_path, params: { credential: assertion }, as: :json
    assert_response :success

    post channels_pin_setup_path, params: { parent_pin: "2480", parent_pin_confirmation: "2480" }
    get channels_watch_path
    assert_response :success
    assert_select ".preview-label", text: "FAMILY FIRST"
    get channels_admin_path
    assert_response :success
    assert_select ".preview-label", text: "FAMILY FIRST"
    assert_select ".admin-page .eyebrow", /FAMILY FIRST/

    other = User.create!(email: "other@example.invalid", username: "otherparent", display_name: "Other", admin: true)
    other_token = InviteCode.issue!(user: other, created_by: nil)
    post channels_registration_options_path, params: { invite_token: other_token }, as: :json
    wrong = WebAuthn::FakeClient.new("https://evil.example")
    credential = wrong.create(challenge: response.parsed_body.fetch("challenge"), user_verified: true)
    post channels_registration_path, params: { credential: credential }, as: :json
    assert_response :unprocessable_entity
    assert_empty other.credentials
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

  test "public waitlist and passkey option requests are limited" do
    10.times do
      post channels_request_path, params: { family_request: { family_name: "", contact_email: "" } }
      assert_response :unprocessable_entity
    end
    post channels_request_path, params: { family_request: { family_name: "Test", contact_email: "test@example.invalid" } }
    assert_response :too_many_requests
    assert_empty FamilyRequest.all

    30.times do
      post channels_login_options_path, params: { username: "missing" }, as: :json
      assert_response :unprocessable_entity
    end
    post channels_login_options_path, params: { username: "missing" }, as: :json
    assert_response :too_many_requests
    assert_match(/Too many attempts/, response.parsed_body.fetch("error"))
  end

  test "public requests fail closed if the rate limiter is unavailable" do
    Rails.cache = ActiveSupport::Cache::NullStore.new
    post channels_request_path, params: { family_request: { family_name: "Test", contact_email: "test@example.invalid" } }
    assert_response :service_unavailable
    assert_empty FamilyRequest.all
  end
end
