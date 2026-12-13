require "test_helper"

class FamilyPreviewTest < ActionDispatch::IntegrationTest
  setup do
    @previous_security = Rails.configuration.x.family_security_enabled
    Rails.configuration.x.family_security_enabled = false
    @previous_user = ENV["RJVCA_USER"]
    @previous_password = ENV["RJVCA_PASS"]
    ENV["RJVCA_USER"] = "test-developer"
    ENV["RJVCA_PASS"] = "test-only-password-123"
    host! "localhost"
  end

  teardown do
    Rails.configuration.x.family_security_enabled = @previous_security
    ENV["RJVCA_USER"] = @previous_user
    ENV["RJVCA_PASS"] = @previous_password
  end

  test "sign in and registration fields retain labels and visible hints" do
    get channels_login_path
    assert_select '.sign-in-page .welcome-brand img[src="/channels/channels-assets/mark.svg"]'
    assert_select '.sign-in-page .welcome-brand', /channels/i
    assert_select '.sign-in-page h1', text: "Welcome back. Sign in with your family username."
    assert_select '.sign-in-page .eyebrow', text: "LOCAL PREVIEW"
    assert_no_match(/Anyone who knows your username/, response.body)
    assert_select 'a[href=?]', "#{channels_path}#install", text: "Install Channels"
    assert_select '.floating-field label[for="username"]', text: "Username"
    assert_select '.floating-field input#username[placeholder="Your username"]'

    get channels_register_path
    assert_select '.floating-field label[for="invite_code"]', text: "Invitation code"
    assert_select '.floating-field input#invite_code[placeholder="Invitation code"][aria-describedby="invite-code-hint"]'
    assert_select '#invite-code-hint', /not needed when using a link/
  end

  test "developer invites a family to register and protect parent mode with a PIN" do
    post channels_request_path, params: { family_request: { family_name: "Example family", contact_email: "family@example.invalid" } }
    request_record = FamilyRequest.last
    post channels_developer_login_path, params: { username: "test-developer", password: "wrong" }
    assert_redirected_to channels_developer_login_path
    post channels_developer_login_path, params: { username: "test-developer", password: "test-only-password-123" }
    assert_redirected_to channels_developer_path
    post channels_developer_invite_path(request_record)
    code = response.body.match(/<strong>([0-9]{4})<\/strong>/)[1]
    family = request_record.reload.invited_user
    delete channels_developer_logout_path

    get channels_register_path
    assert_select "form[action=?][method=post]", channels_register_path
    post channels_register_path, params: { username: "Example_Family", invite_code: code }
    assert_redirected_to channels_profiles_path
    assert_equal "example_family", family.reload.username
    assert_empty family.credentials
    assert_nil family.parent_pin_digest
    assert InviteCode.find_by!(invited_user: family).used_by_id == family.id
    get channels_profiles_path
    assert_response :success
    assert_select "a[href=?]", channels_parent_path
    get channels_parent_path
    assert_redirected_to channels_pin_setup_path
    post channels_pin_setup_path, params: { parent_pin: "2480", parent_pin_confirmation: "2481" }
    assert_redirected_to channels_pin_setup_path
    assert_nil family.reload.parent_pin_digest
    post channels_pin_setup_path, params: { parent_pin: "2480", parent_pin_confirmation: "2480" }
    assert_redirected_to channels_settings_path
    assert family.reload.parent_pin_digest.present?
    get channels_profiles_path
    post channels_unlock_parent_path
    assert_redirected_to channels_parent_path
    post channels_unlock_parent_path, params: { parent_pin: "2480" }
    assert_redirected_to channels_watch_path
    post channels_create_profile_path, params: { family_profile: { name: "Watcher", avatar_color: 2 } }
    assert_redirected_to channels_settings_path
    profile = family.family_profiles.find_by!(name: "Watcher")
    post channels_select_profile_path(profile)
    assert_redirected_to channels_watch_path
    get channels_settings_path
    assert_response :not_found
    post channels_unlock_parent_path, params: { parent_pin: "2480" }
    get channels_settings_path
    assert_response :success
    delete channels_logout_path
    post channels_login_path, params: { username: "EXAMPLE_FAMILY" }
    assert_redirected_to channels_profiles_path

    post channels_developer_login_path, params: { username: "test-developer", password: "test-only-password-123" }
    post channels_developer_invite_path(request_record)
    assert_redirected_to channels_developer_path
    follow_redirect!
    assert_match(/already registered/, response.body)
  end

  test "registration enforces single-use invitations and username uniqueness" do
    family = User.create!(email: "pending@example.invalid", display_name: "Pending", admin: true)
    token, code = InviteCode.issue_with_code!(user: family, created_by: nil)
    invite = InviteCode.last
    User.create!(email: "other@example.invalid", username: "taken", display_name: "Other", admin: true)
    post channels_register_path, params: { username: "taken", invite_code: code }
    assert_response :unprocessable_entity
    assert_select '[role="alert"]', text: "This username is unavailable."
    assert_nil invite.reload.used_by_id
    post channels_register_path, params: { username: "pendingfamily", invite_token: token }
    assert_redirected_to channels_profiles_path
    delete channels_logout_path
    post channels_register_path, params: { username: "anothername", invite_code: code }
    assert_response :unprocessable_entity
    post channels_register_path, params: { username: "anothername", invite_token: token }
    assert_response :unprocessable_entity
  end

  test "expired and revoked invitations fail and pending usernames cannot sign in" do
    family = User.create!(email: "pending@example.invalid", username: "pending", display_name: "Pending", admin: true)
    token, code = InviteCode.issue_with_code!(user: family, created_by: nil)
    invite = InviteCode.last
    post channels_login_path, params: { username: "pending" }
    assert_redirected_to channels_login_path
    invite.update!(registration_code_expires_at: 1.second.ago)
    post channels_register_path, params: { username: "pending", invite_code: code }
    assert_response :unprocessable_entity
    invite.update!(revoked_at: Time.current)
    post channels_register_path, params: { username: "pending", invite_token: token }
    assert_response :unprocessable_entity
    assert_nil invite.reload.used_by_id
  end

  test "code attempts are limited while a valid invitation link remains usable" do
    family = User.create!(email: "pending@example.invalid", display_name: "Pending", admin: true)
    token, code = InviteCode.issue_with_code!(user: family, created_by: nil)
    5.times do
      post channels_register_path, params: { username: "pending", invite_code: "99999" }
      assert_response :unprocessable_entity
    end
    post channels_register_path, params: { username: "pending", invite_code: code }
    assert_response :too_many_requests
    assert_select '[role="alert"]', /Too many code attempts/
    post channels_register_path, params: { username: "pending", invite_token: token }
    assert_redirected_to channels_profiles_path
  end

  test "existing passkey families can sign in without deleting their credentials or PIN" do
    family = User.create!(email: "existing@example.invalid", username: "existing", display_name: "Existing", admin: true)
    register_passkey(family)
    family.set_parent_pin!("1234")
    credential_id = family.credentials.first.id
    pin_digest = family.reload.parent_pin_digest
    get channels_parent_path
    assert_response :success
    assert_select "a", text: /Forgot PIN/, count: 0
    assert_select "main" do |elements|
      assert_no_match(/passkey/i, elements.first.text)
    end
    delete channels_logout_path
    get channels_login_path
    assert_select "form[action=?][method=post]", channels_login_path
    assert_select 'input[name="username"]'
    post channels_login_path, params: { username: "existing" }
    assert_redirected_to channels_profiles_path
    post channels_unlock_parent_path, params: { parent_pin: "1234" }
    assert_redirected_to channels_watch_path
    assert_equal credential_id, family.credentials.first.id
    assert_equal pin_digest, family.reload.parent_pin_digest
  end

  test "existing families without a PIN can select children but must set a PIN for parent mode" do
    family = User.create!(email: "existing@example.invalid", username: "existing", display_name: "Existing", admin: true)
    _, code = InviteCode.issue_with_code!(user: family, created_by: nil)
    post channels_register_path, params: { username: "existing", invite_code: code }
    child = family.family_profiles.create!(name: "Child")
    delete channels_logout_path
    post channels_login_path, params: { username: "existing" }
    assert_redirected_to channels_profiles_path

    post channels_select_profile_path(child)
    get channels_watch_path
    assert_response :success
    assert_select "a[href=?]", channels_settings_path, count: 0
    assert_select ".empty-state", text: /ask a parent/, count: 2
    get channels_pin_setup_path
    assert_response :not_found
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    assert_response :not_found
    assert_nil family.reload.parent_pin_digest
    get channels_settings_path
    assert_response :not_found

    get channels_profiles_path
    get channels_parent_path
    assert_redirected_to channels_pin_setup_path
    other_session = family.login_sessions.create!(token_digest: LoginSession.digest("other-session"),
      expires_at: 1.day.from_now, parent_unlocked_until: 10.minutes.from_now)
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    assert_redirected_to channels_settings_path
    assert_nil other_session.reload.parent_unlocked_until
    get channels_profiles_path
    get channels_parent_path
    assert_response :success
    post channels_unlock_parent_path, params: { parent_pin: "0000" }
    assert_redirected_to channels_parent_path
    get channels_settings_path
    assert_redirected_to channels_profiles_path
    post channels_unlock_parent_path, params: { parent_pin: "1234" }
    assert_redirected_to channels_watch_path
    get channels_settings_path
    assert_response :success
  end

  test "child profiles cannot access parent screens or actions" do
    family = User.create!(email: "family@example.invalid", username: "family", display_name: "Family", admin: true)
    _, code = InviteCode.issue_with_code!(user: family, created_by: nil)
    post channels_register_path, params: { username: "family", invite_code: code }
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    child = family.family_profiles.create!(name: "Child")
    post channels_select_profile_path(child)

    [ channels_settings_path, channels_search_channels_path, channels_admin_path,
      channels_import_status_path(1), channels_pin_setup_path ].each do |path|
      get path
      assert_response :not_found, "Child could access #{path}"
    end
    [
      [ :patch, channels_settings_path ],
      [ :post, channels_add_channel_path ],
      [ :post, channels_add_suggestion_path(1) ],
      [ :post, channels_import_search_channel_path ],
      [ :post, channels_video_platform_request_path ],
      [ :post, channels_import_request_path(1) ],
      [ :post, channels_sync_channel_path(1) ],
      [ :post, channels_create_profile_path ],
      [ :delete, channels_delete_profile_path(child) ],
      [ :post, channels_pin_setup_path ]
    ].each do |method, path|
      public_send method, path
      assert_response :not_found, "Child could access #{path}"
    end
    assert family.family_profiles.exists?(child.id)
    assert family.reload.verify_parent_pin("1234")
  end

  test "parent PIN attempts are locked even when family passkeys are bypassed" do
    family = User.create!(email: "family@example.invalid", username: "family", display_name: "Family", admin: true)
    _, code = InviteCode.issue_with_code!(user: family, created_by: nil)
    post channels_register_path, params: { username: "family", invite_code: code }
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    get channels_profiles_path
    5.times do
      post channels_unlock_parent_path, params: { parent_pin: "0000" }
      assert_redirected_to channels_parent_path
    end
    post channels_unlock_parent_path, params: { parent_pin: "1234" }
    assert_redirected_to channels_parent_path
    get channels_settings_path
    assert_redirected_to channels_profiles_path
    travel 16.minutes do
      post channels_unlock_parent_path, params: { parent_pin: "1234" }
      assert_redirected_to channels_watch_path
      get channels_settings_path
      assert_response :success
    end
  end

  test "preview works on production origin and localhost IP and never opens developer access" do
    family = User.create!(email: "preview@example.invalid", display_name: "Preview", admin: true)
    _, code = InviteCode.issue_with_code!(user: family, created_by: nil)
    @previous_env = Rails.env
    @previous_cache = Rails.cache
    Rails.env = "production"
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    host! "azinger.io"
    https!
    post channels_register_path, params: { username: "previewfamily", invite_code: code }
    assert_redirected_to channels_profiles_path
    get channels_parent_path
    assert_redirected_to channels_pin_setup_path
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    assert_redirected_to channels_settings_path
    get channels_profiles_path
    post channels_unlock_parent_path, params: { parent_pin: "1234" }
    assert_redirected_to channels_watch_path
    get channels_developer_path
    assert_redirected_to channels_developer_login_path
    delete channels_logout_path
    post channels_login_path, params: { username: "previewfamily" }
    assert_redirected_to channels_profiles_path
    Rails.env = "test"
    host! "127.0.0.1"
    https!(false)
    delete channels_logout_path
    post channels_login_path, params: { username: "previewfamily" }
    assert_redirected_to channels_profiles_path
  ensure
    Rails.env = @previous_env
    Rails.cache = @previous_cache
  end
end
