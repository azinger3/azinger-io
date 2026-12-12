require "test_helper"
require "erb"
require "yaml"
require "open3"
require "tmpdir"

class InfrastructureConfigurationTest < ActiveSupport::TestCase
  test "data root separates databases and uploaded files by environment" do
    previous = ENV.to_h.slice("CHANNELS_DATA_ROOT", "CHANNELS_DB_DIR", "CHANNELS_FILES_DIR")
    ENV["CHANNELS_DATA_ROOT"] = "/tmp/channels-data"
    ENV.delete("CHANNELS_DB_DIR")
    ENV.delete("CHANNELS_FILES_DIR")
    databases = YAML.safe_load(ERB.new(Rails.root.join("config/database.yml").read).result, aliases: true)
    storage = YAML.safe_load(ERB.new(Rails.root.join("config/storage.yml").read).result)

    assert_equal "/tmp/channels-data/db/development.sqlite3", databases.dig("development", "database")
    assert_equal "/tmp/channels-data/db/test.sqlite3", databases.dig("test", "database")
    %w[primary cache queue cable].each do |name|
      suffix = name == "primary" ? "" : "_#{name}"
      assert_equal "/tmp/channels-data/db/production#{suffix}.sqlite3", databases.dig("production", name, "database")
    end
    assert_equal "/tmp/channels-data/files", storage.dig("local", "root")
    assert_equal "/tmp/channels-data/files/test", storage.dig("test", "root")
  ensure
    %w[CHANNELS_DATA_ROOT CHANNELS_DB_DIR CHANNELS_FILES_DIR].each { |key| ENV[key] = previous[key] }
  end

  test "individual directories override the data root" do
    previous = ENV.to_h.slice("CHANNELS_DB_DIR", "CHANNELS_FILES_DIR")
    ENV["CHANNELS_DB_DIR"] = "/tmp/channels-db"
    ENV["CHANNELS_FILES_DIR"] = "/tmp/channels-files"
    databases = YAML.safe_load(ERB.new(Rails.root.join("config/database.yml").read).result, aliases: true)
    storage = YAML.safe_load(ERB.new(Rails.root.join("config/storage.yml").read).result)

    assert_equal "/tmp/channels-db/development.sqlite3", databases.dig("development", "database")
    assert_equal "/tmp/channels-files", storage.dig("local", "root")
  ensure
    %w[CHANNELS_DB_DIR CHANNELS_FILES_DIR].each { |key| ENV[key] = previous[key] }
  end

  test "keyvault follows the data root or secrets directory override" do
    Dir.mktmpdir do |log_dir|
      env = { "RAILS_ENV" => "test", "CHANNELS_DATA_ROOT" => "/tmp/channels-data",
              "CHANNELS_SECRETS_DIR" => nil, "CHANNELS_LOG_DIR" => log_dir }
      code = "puts Rails.configuration.x.keyvault_path; puts Rails.configuration.x.appconfig_path"
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, Rails.root.join("bin/rails").to_s, "runner", code)
      assert status.success?, stderr
      assert_equal [ "/tmp/channels-data/secrets/keyvault.env", "/tmp/channels-data/config/appconfig.env" ], stdout.lines.map(&:strip)

      env["CHANNELS_SECRETS_DIR"] = "/tmp/channels-secrets"
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, Rails.root.join("bin/rails").to_s, "runner", code)
      assert status.success?, stderr
      assert_equal [ "/tmp/channels-secrets/keyvault.env", "/tmp/channels-data/config/appconfig.env" ], stdout.lines.map(&:strip)
    end
  end

  test "production logs to stdout and the configured log file" do
    Dir.mktmpdir do |log_dir|
      env = {
        "RAILS_ENV" => "production",
        "CHANNELS_LOG_DIR" => log_dir,
        "SECRET_KEY_BASE_DUMMY" => "1",
        "RAILS_LOG_LEVEL" => "info"
      }
      code = 'Rails.logger.tagged("request-123") { Rails.logger.info("channels message") }'
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, Rails.root.join("bin/rails").to_s, "runner", code)

      assert status.success?, stderr
      [ stdout, File.read(File.join(log_dir, "production.log")) ].each do |output|
        assert_includes output, "[request-123] channels message"
      end
    end
  end
end
