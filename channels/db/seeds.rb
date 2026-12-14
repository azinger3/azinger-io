if Rails.env.development?
  User.transaction do
    preview = User.find_by(email: "preview@example.invalid")
    user = User.find_by(email: "testparentuser@example.invalid")
    if preview && !user
      user = preview
      user.update!(email: "testparentuser@example.invalid", display_name: "testparentuser", admin: true)
    else
      user ||= User.create!(email: "testparentuser@example.invalid", display_name: "testparentuser", admin: true)
      if preview && preview != user
        user.update!(registered_at: preview.registered_at) if user.registered_at.nil? && preview.registered_at.present?
        preview.user_channels.find_each do |subscription|
          existing = user.user_channels.find_by(channel_id: subscription.channel_id)
          existing ? subscription.destroy! : subscription.update!(user: user)
        end
        LoginSession.where(user: preview).update_all(user_id: user.id)
        ApiRequestLog.where(triggered_by_user_id: preview.id).update_all(triggered_by_user_id: user.id)
        %i[created_by_id used_by_id invited_user_id].each do |column|
          InviteCode.where(column => preview.id).update_all(column => user.id)
        end
        User.where(whitelist_owner_id: preview.id).update_all(whitelist_owner_id: user.id)
        preview.destroy!
      end
      user.update!(display_name: "testparentuser", admin: true, whitelist_owner: nil)
    end
    kid = User.find_or_initialize_by(email: "testkiduser@example.invalid")
    kid.update!(display_name: "testkiduser", admin: false, whitelist_owner: user)
    user.update!(username: "testparentuser") if user.username.blank?
    user.family_profiles.find_or_create_by!(name: kid.display_name)
  end

  user = User.find_by!(email: "testparentuser@example.invalid")
  [
    [ "demo-space", "Little Explorers", "@littleexplorers", "A tiny tour of the solar system", "Why does the moon change shape?" ],
    [ "demo-craft", "The Craft Corner", "@craftcorner", "Make a paper rocket", "A colorful afternoon of crafting" ],
    [ "demo-nature", "Wild Wonder", "@wildwonder", "Meet the busy honeybee", "A walk through the rainforest" ],
    [ "demo-science", "Curious Lab", "@curiouslab", "A little bit of science magic", "Experiments you can do at home" ],
    [ "demo-stories", "Storytime Studio", "@storystudio", "A story in sixty seconds", "The adventures of a little cloud" ]
  ].each_with_index do |(id, title, handle, short_title, episode_title), index|
    channel = Channel.find_or_create_by!(video_platform_channel_id: id) do |record|
      record.title = title
      record.handle = handle
    end
    UserChannel.find_or_create_by!(user: user, channel: channel) { |record| record.position = index }
    [ [ short_title, true ], [ episode_title, false ] ].each do |video_title, is_short|
      Video.find_or_create_by!(channel: channel, title: video_title) do |video|
        video.is_short = is_short
        video.published_at = (index + 1).days.ago
      end
    end
  end
end
