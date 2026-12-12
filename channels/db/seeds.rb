if Rails.env.development?
  user = User.find_or_create_by!(email: "preview@example.invalid") do |record|
    record.display_name = "Preview household"
    record.admin = true
  end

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
