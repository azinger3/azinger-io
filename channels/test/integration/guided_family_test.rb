require "test_helper"
require "tmpdir"

class GuidedFamilyTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    host! "localhost"
    @previous_user = ENV["RJVCA_USER"]
    @previous_password = ENV["RJVCA_PASS"]
    ENV["RJVCA_USER"] = "test-developer"
    ENV["RJVCA_PASS"] = "test-only-password"
  end

  teardown do
    ENV["RJVCA_USER"] = @previous_user
    ENV["RJVCA_PASS"] = @previous_password
  end

  test "waitlist to family setup and developer support stays isolated" do
    get channels_path
    assert_response :success
    assert_select "a[href=?]", channels_waitlist_path
    post channels_waitlist_path, params: { waitlist_entry: { family_name: "Example family", contact_email: "parent@example.invalid" } }
    assert_redirected_to channels_login_path
    waitlist_entry = WaitlistEntry.last
    assert_equal "pending", waitlist_entry.status

    get channels_developer_path
    assert_redirected_to channels_developer_login_path
    post channels_developer_login_path, params: { username: "test-developer", password: "wrong" }
    assert_redirected_to channels_developer_login_path
    post channels_developer_login_path, params: { username: "test-developer", password: "test-only-password" }
    assert_redirected_to channels_developer_path
    get channels_developer_path
    assert_select "h2", "Waitlist"
    assert_select ".history-row", /Example family/
    post channels_developer_invite_path(waitlist_entry)
    assert_response :success
    assert_select 'meta[name="referrer"][content="same-origin"]'
    code = response.body.match(/<strong>([0-9]{4})<\/strong>/)[1]
    family = waitlist_entry.reload.invited_user
    assert_equal "invited", waitlist_entry.status
    assert_nil family.username
    delete channels_developer_logout_path

    post channels_register_path, params: { invite_code: code, username: "newfamily" }
    assert_redirected_to channels_profiles_path
    assert_equal "newfamily", family.reload.username
    get channels_developer_path
    assert_redirected_to channels_developer_login_path
    post channels_pin_setup_path, params: { parent_pin: "2480", parent_pin_confirmation: "2480" }
    assert_redirected_to channels_settings_path
    post channels_create_profile_path, params: { family_profile: { name: "Watcher", avatar_color: 2 } }
    assert_redirected_to channels_settings_path
    profile = family.family_profiles.find_by!(name: "Watcher")
    channel = Channel.create!(video_platform_channel_id: "family-video", title: "Family channel", handle: "@braves")
    post channels_add_suggestion_path(channel)
    assert_redirected_to channels_settings_path
    assert family.channels.exists?(channel.id)
    other = User.create!(email: "other@example.invalid", username: "otherfamily", display_name: "Other", admin: true)
    other_profile = other.family_profiles.create!(name: "Private")
    post channels_select_profile_path(other_profile)
    assert_response :not_found

    get channels_profiles_path
    assert_select "h1", /Who’s watching/
    get channels_settings_path
    assert_redirected_to channels_profiles_path
    post channels_select_profile_path(profile)
    get channels_watch_path
    assert_response :success
    assert_select "a", text: /Manage channels/, count: 0
    post channels_create_profile_path, params: { family_profile: { name: "Unauthorized" } }
    assert_response :not_found
    post channels_unlock_parent_path, params: { parent_pin: "2480" }
    assert_redirected_to channels_watch_path
    get channels_settings_path
    assert_response :success
    travel 16.minutes do
      get channels_settings_path
      assert_redirected_to channels_profiles_path
    end

    post channels_developer_login_path, params: { username: "test-developer", password: "test-only-password" }
    assert_redirected_to channels_developer_path
    get channels_developer_family_path(family)
    assert_response :success
    assert_select "p", /Family channel/
    assert_select "p", /Watcher/
    assert_equal 1, SupportAccess.where(user: family, action: "read_only_view").count
    get channels_settings_path
    assert_redirected_to channels_login_path
  end

  test "old waitlist links and submitted forms continue to work" do
    get "/channels/request"
    assert_response :success
    assert_select "form[action=?]", channels_waitlist_path

    post "/channels/request", params: { family_request: { family_name: "Existing form", contact_email: "old@example.invalid" } }
    assert_redirected_to channels_login_path
    entry = WaitlistEntry.find_by!(family_name: "Existing form")
    assert_equal "old@example.invalid", entry.contact_email

    post channels_developer_login_path, params: { username: "test-developer", password: "test-only-password" }
    post "/channels/developer/requests/#{entry.id}/invite"
    assert_response :success
    assert_equal "invited", entry.reload.status
  end

  test "parent PIN lockout does not allow resetting an existing PIN" do
    parent = User.create!(email: "parent@example.invalid", username: "parenttest", display_name: "Parent", admin: true)
    register_family(parent)
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    pin_digest = parent.reload.parent_pin_digest
    get channels_profiles_path
    5.times { post channels_unlock_parent_path, params: { parent_pin: "0000" } }
    post channels_unlock_parent_path, params: { parent_pin: "1234" }
    assert_redirected_to channels_parent_path
    get channels_settings_path
    assert_redirected_to channels_profiles_path
    get channels_pin_setup_path
    assert_response :not_found
    post channels_pin_setup_path, params: { parent_pin: "5678", parent_pin_confirmation: "5678" }
    assert_response :not_found
    assert_equal pin_digest, parent.reload.parent_pin_digest
    get "/channels/pin/reset"
    assert_response :not_found
    post "/channels/pin/reset/options", as: :json
    assert_response :not_found
    post "/channels/pin/reset/verify", as: :json
    assert_response :not_found
  end

  test "developer attempts are limited even if credentials are correct" do
    5.times do
      post channels_developer_login_path, params: { username: "test-developer", password: "wrong" }
      assert_redirected_to channels_developer_login_path
    end
    post channels_developer_login_path, params: { username: "test-developer", password: "test-only-password" }
    assert_response :too_many_requests
    assert_select '[role="alert"]', text: "Too many attempts. Try again in 15 minutes."
    travel 16.minutes do
      post channels_developer_login_path, params: { username: "test-developer", password: "test-only-password" }
      assert_redirected_to channels_developer_path
    end
  end

  test "channel search and import use only the selected family" do
    parent = User.create!(email: "search@example.invalid", username: "searchparent", display_name: "Parent", admin: true)
    register_family(parent)
    post channels_pin_setup_path, params: { parent_pin: "1234", parent_pin_confirmation: "1234" }
    get channels_settings_path
    assert_select "h2", text: "Find channels"
    id = "UC" + "a" * 22
    playlist = "UU" + "a" * 22
    client = Object.new
    client.define_singleton_method(:call) do |endpoint, _params|
      case endpoint
      when "search.list" then { "items" => [ { "id" => { "channelId" => id }, "snippet" => { "title" => "Search result" } } ] }
      when "channels.list" then { "items" => [ { "id" => id, "snippet" => { "title" => "Search result" }, "contentDetails" => { "relatedPlaylists" => { "uploads" => playlist } } } ] }
      when "playlistItems.list" then { "items" => [] }
      else raise "Unexpected endpoint"
      end
    end
    singleton = VideoPlatformApiClient.singleton_class
    original_new = VideoPlatformApiClient.method(:new)
    singleton.define_method(:new) { |**| client }
    begin
      get channels_search_channels_path, params: { q: "science" }
      assert_response :success
      assert_select "form[action*=?]", "channel_id=#{id}"
      perform_enqueued_jobs { post channels_import_search_channel_path, params: { channel_id: id } }
      assert_redirected_to channels_import_status_path(ChannelImport.last)
      assert parent.channels.exists?(video_platform_channel_id: id)
      other = User.create!(email: "else@example.invalid", username: "elseparent", display_name: "Other", admin: true)
      assert_not other.channels.exists?(video_platform_channel_id: id)
      client.define_singleton_method(:call) { |*, **| { "items" => [ {} ] } }
      get channels_search_channels_path, params: { q: "science" }
      assert_redirected_to channels_settings_path
      follow_redirect!
      assert_match(/invalid search results/, response.body)
    ensure
      singleton.define_method(:new, original_new)
    end
  end

  test "waitlist validation and developer credentials fail closed" do
    post channels_waitlist_path, params: { waitlist_entry: { family_name: "", contact_email: "bad" } }
    assert_response :unprocessable_entity
    assert_equal 0, WaitlistEntry.count
    assert_select '.floating-field label[for="waitlist_entry_contact_email"]', text: "Parent email"
    assert_select '.floating-field input#waitlist_entry_contact_email[placeholder="Parent email"][value="bad"]'
    previous_path = Rails.configuration.x.keyvault_path
    ENV.delete("RJVCA_USER")
    ENV.delete("RJVCA_PASS")
    Dir.mktmpdir do |root|
      Rails.configuration.x.keyvault_path = File.join(root, "missing.env")
      post channels_developer_login_path, params: { username: "test", password: "test" }
      assert_response :service_unavailable
      assert_select '[role="alert"]', text: "Developer credentials are not configured."
      assert_equal 0, DeveloperSession.count
    end
  ensure
    Rails.configuration.x.keyvault_path = previous_path
  end
end
