require "test_helper"

class ChannelsAssetsTest < ActionDispatch::IntegrationTest
  setup { host! "localhost" }

  test "application assets and PWA icons stay under the channels path" do
    get channels_login_path
    assert_response :success
    assert_select 'link[rel="stylesheet"][href^="/channels/assets/"]'
    assert_select '.sign-in-page .welcome-brand img[src="/channels/channels-assets/mark.svg"]'
    assert_select '.sign-in-page .welcome-brand', /channels/i
    assert_select ".sign-in-page h1", text: "Welcome back. Sign in with your family username."
    assert_select ".sign-in-content > p > a.text-link" do |links|
      assert_equal [
        [ "Install the app", "#{channels_path}#install" ],
        [ "Join waitlist", channels_request_path ],
        [ "Accept invite", channels_register_path ],
        [ "Developer access", channels_developer_login_path ]
      ], links.map { |link| [ link.text, link["href"] ] }
    end
    assert_select 'link[rel="icon"][href="/channels/icon.svg"]'
    assert_select 'link[rel="apple-touch-icon"][sizes="180x180"][href="/channels/apple-touch-icon-v2.png"]'
    assert_select 'meta[name="theme-color"][content="#000000"]'

    get channels_manifest_path, as: :json
    assert_response :success
    assert_equal "/channels/login", response.parsed_body.fetch("start_url")
    assert_equal "#000000", response.parsed_body.fetch("theme_color")
    assert_equal "#000000", response.parsed_body.fetch("background_color")
    assert response.parsed_body.fetch("icons").all? { |icon| icon.fetch("src").start_with?("/channels/") }
    %w[icon.svg icon.png icon-192.png apple-touch-icon.png apple-touch-icon-v2.png channels-assets/mark.svg channels-assets/ui-icons.svg channels-assets/settings-icons.svg].each do |asset|
      get "/channels/#{asset}"
      assert_response :success
    end
  end

  test "landing page emphasizes installation and retains browser access" do
    get channels_path
    assert_response :success
    assert_select '.welcome-brand img[src="/channels/channels-assets/mark.svg"]'
    assert_select '#install h2', text: "Install Channels"
    assert_select '#install h3', text: "Android · Chrome"
    assert_select '#install h3', text: "iPhone · Safari"
    assert_select '#install h3', text: "Desktop · Chrome"
    assert_select 'a[href=?]:not(.primary-button)', channels_login_path, text: "Sign in"
    assert_select 'a[href=?]', channels_request_path, text: "Join waitlist"
  end

  test "iPhone home screen icon is an opaque 180-pixel PNG" do
    get "/channels/apple-touch-icon-v2.png"
    assert_response :success
    assert_equal "image/png", response.media_type
    assert_equal "\x89PNG\r\n\x1a\n".b, response.body.byteslice(0, 8)
    assert_equal [ 180, 180 ], response.body.byteslice(16, 8).unpack("NN")
    assert_equal 2, response.body.getbyte(25)
  end

  test "legacy root-scoped session cookie is expired" do
    cookies[:_channels_session] = "old-session"
    get channels_login_path
    assert_response :success
    assert_match(/_channels_session=; path=\/;/i, response.headers["set-cookie"].to_s)
  end
end
