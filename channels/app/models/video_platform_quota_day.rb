class VideoPlatformQuotaDay < ApplicationRecord
  UNIT_LIMIT = 10_000
  SEARCH_LIMIT = 100

  def self.today
    Time.current.in_time_zone("Pacific Time (US & Canada)").to_date
  end

  def self.reserve!(endpoint)
    transaction do
      record = create_or_find_by!(day: today)
      record.lock!
      attribute = endpoint == "search.list" ? :searches : :units
      limit = attribute == :searches ? SEARCH_LIMIT : UNIT_LIMIT
      raise VideoPlatformApiClient::Error, "Daily local #{attribute} quota reached." if record.public_send(attribute) >= limit

      record.increment!(attribute)
    end
  end
end
