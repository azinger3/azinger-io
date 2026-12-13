require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Channels
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1
    config.assets.prefix = "/channels/assets"
    config.x.family_security_enabled = ENV["CHANNELS_FAMILY_SECURITY_ENABLED"] == "true"
    data_root = ENV.fetch("CHANNELS_DATA_ROOT", File.join(Dir.home, "azinger.io", "channels"))
    secrets_dir = ENV.fetch("CHANNELS_SECRETS_DIR", File.join(data_root, "secrets"))
    config.credentials.content_path = File.join(secrets_dir, "credentials.yml.enc")
    config.credentials.key_path = File.join(secrets_dir, "master.key")
    config.x.keyvault_path = File.join(secrets_dir, "keyvault.env")
    config.x.appconfig_path = File.join(data_root, "config", "appconfig.env")
    config.paths["log"] = File.join(ENV.fetch("CHANNELS_LOG_DIR", File.join(data_root, "log")), "#{Rails.env}.log")

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
