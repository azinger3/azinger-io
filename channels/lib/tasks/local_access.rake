namespace :channels do
  desc "Generate a one-time localhost invitation for the development parent"
  task parent_invite: :environment do
    abort "This task is available only in development." unless Rails.env.development?
    parent = User.find_by!(email: "testparentuser@example.invalid", admin: true)
    abort "The parent already has a passkey. This task cannot replace it." if parent.credentials.exists?
    port = ENV.fetch("CHANNELS_PORT", "3003")
    abort "CHANNELS_PORT must be a valid port number." unless port.match?(/\A\d+\z/) && port.to_i.between?(1, 65_535)

    token = nil
    InviteCode.transaction do
      InviteCode.available.where(invited_user: parent).update_all(revoked_at: Time.current)
      token = InviteCode.issue!(user: parent, created_by: nil)
    end
    puts "Open this private, one-time link in your browser within 24 hours:"
    puts "http://localhost:#{port}/channels/register##{token}"
  end
end
