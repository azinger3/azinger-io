require "test_helper"
require "erb"
require "yaml"

class DatabaseConfigurationTest < ActiveSupport::TestCase
  test "development defaults to the external database directory" do
    previous = ENV.delete("LANDING_DB_DIR")
    previous_root = ENV.delete("LANDING_DATA_ROOT")
    config = YAML.safe_load(ERB.new(Rails.root.join("config/database.yml").read).result, aliases: true)

    assert_equal File.join(Dir.home, "azinger.io", "landing", "db", "development.sqlite3"), config.dig("development", "database")
    assert_equal File.join(Dir.home, "azinger.io", "landing", "db", "production.sqlite3"), config.dig("production", "primary", "database")
  ensure
    ENV["LANDING_DB_DIR"] = previous
    ENV["LANDING_DATA_ROOT"] = previous_root
  end

  test "database directory override keeps environments and production databases separate" do
    previous = ENV["LANDING_DB_DIR"]
    ENV["LANDING_DB_DIR"] = "/tmp/landing-databases"
    config = YAML.safe_load(ERB.new(Rails.root.join("config/database.yml").read).result, aliases: true)

    assert_equal "/tmp/landing-databases/development.sqlite3", config.dig("development", "database")
    assert_equal "/tmp/landing-databases/test.sqlite3", config.dig("test", "database")
    %w[primary cache cable].each do |name|
      suffix = name == "primary" ? "" : "_#{name}"
      assert_equal "/tmp/landing-databases/production#{suffix}.sqlite3", config.dig("production", name, "database")
    end
    assert_nil config.dig("production", "queue")
  ensure
    ENV["LANDING_DB_DIR"] = previous
  end

  test "data root controls databases unless the database directory is overridden" do
    previous_root = ENV["LANDING_DATA_ROOT"]
    previous_dir = ENV.delete("LANDING_DB_DIR")
    ENV["LANDING_DATA_ROOT"] = "/tmp/landing-data"
    config = YAML.safe_load(ERB.new(Rails.root.join("config/database.yml").read).result, aliases: true)

    assert_equal "/tmp/landing-data/db/development.sqlite3", config.dig("development", "database")
    assert_equal "/tmp/landing-data/db/test.sqlite3", config.dig("test", "database")
    assert_equal "/tmp/landing-data/db/production.sqlite3", config.dig("production", "primary", "database")
  ensure
    ENV["LANDING_DATA_ROOT"] = previous_root
    ENV["LANDING_DB_DIR"] = previous_dir
  end

  test "uploads and test uploads use separate external locations" do
    previous_root = ENV["LANDING_DATA_ROOT"]
    previous_dir = ENV.delete("LANDING_FILES_DIR")
    ENV["LANDING_DATA_ROOT"] = "/tmp/landing-data"
    config = YAML.safe_load(ERB.new(Rails.root.join("config/storage.yml").read).result)

    assert_equal "/tmp/landing-data/files", config.dig("local", "root")
    assert_equal "/tmp/landing-data/files/test", config.dig("test", "root")
    ENV["LANDING_FILES_DIR"] = "/tmp/landing-files"
    config = YAML.safe_load(ERB.new(Rails.root.join("config/storage.yml").read).result)
    assert_equal "/tmp/landing-files", config.dig("local", "root")
    assert_equal "/tmp/landing-files/test", config.dig("test", "root")
  ensure
    ENV["LANDING_DATA_ROOT"] = previous_root
    ENV["LANDING_FILES_DIR"] = previous_dir
  end
end
