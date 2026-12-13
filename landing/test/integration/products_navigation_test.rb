require "test_helper"

class ProductsNavigationTest < ActionDispatch::IntegrationTest
  test "shared navigation links to home and social profiles on every page" do
    [ root_path, products_path, taps_path, dcs_path ].each do |path|
      get path
      assert_response :success
      assert_select "nav[aria-label=?]", "Main navigation" do
        assert_select "a[href=?][aria-label=?]", root_path, "azinger.io home"
        assert_select "a[href=?][target=?][rel~=noopener][aria-label=?] svg",
          "https://github.com/azinger3", "_blank", "GitHub (opens in a new tab)"
        assert_select "a[href=?][target=?][rel~=noopener][aria-label=?] svg",
          "https://linkedin.com/in/rob-azinger", "_blank", "LinkedIn (opens in a new tab)"
      end
    end
  end

  test "visitors can navigate from home to the product insight and back" do
    get root_path
    assert_response :success
    assert_select "a[href=?][aria-label=?]", products_path, "Products"
    assert_select '.grid li[title="TV"] a[href=?][aria-label=?]', "http://localhost:3003/channels", "Channels" do
      assert_select 'span[aria-hidden="true"]', "📺"
    end

    get products_path
    assert_response :success
    assert_select "h1", "Products."
    assert_select ".product-grid li", 10
    assert_select ".product-grid a[href=?]", "/products/taps", 1
    assert_select ".product-grid li:nth-child(2) a[href=?]", "/products/dcs" do
      assert_select ".product-label", "Automotive advertising"
    end
    assert_select ".product-grid a", 2
    assert_select ".product-grid a .product-status", text: "Explore", count: 2

    get taps_path
    assert_response :success
    assert_select "nav[aria-label=?] span:last-child", "Breadcrumb", "Insights"
    assert_select "h1", /Internal IT fulfillment/
    assert_select ".insight-card h2", "The problem"
    assert_select ".insight-card h2", "The solution"
    assert_select ".insight-card" do
      assert_select "h2", "Imaging, refresh & disposal"
      assert_select "p", /automated imaging and provisioning/
      assert_select "p", /DoD GDisk wiping in our onsite lab/
    end
    assert_select "a[href=?]", products_path, text: /Back to Products/
  end

  test "TV links to Channels on the same origin in production" do
    previous_env = Rails.env
    Rails.env = "production"
    get root_path
    assert_response :success
    assert_select '.grid li[title="TV"] a[href=?][aria-label=?]', "/channels", "Channels"
  ensure
    Rails.env = previous_env
  end

  test "visitors can explore automotive inventory syndication and return to products" do
    get dcs_path
    assert_response :success
    assert_select "nav[aria-label=?] span:last-child", "Breadcrumb", "Insights"
    assert_select "h1", /Automotive inventory syndication/
    assert_select ".insights-heading .eyebrow", /2006–2010/
    assert_select ".insights-meta", /Customer service representative, data specialist/
    assert_select ".insight-card h2", "The problem"
    assert_select ".insight-card h2", "The solution & my contribution"
    assert_select ".insight-card h2", "Dealer onboarding & data operations"
    assert_select ".insight-card h2", "Internal tooling & QA feedback"
    assert_select ".insight-card h2", "Source code & architecture"
    assert_select "a[href=?]", products_path, text: /Back to Products/
  end

  test "old product URLs are no longer available" do
    get "/products/it-asset-lifecycle"
    assert_response :not_found

    get "/products/automotive-inventory-syndication"
    assert_response :not_found
  end
end
