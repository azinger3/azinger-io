class RenameVideoPlatformIdentifiers < ActiveRecord::Migration[8.1]
  def change
    rename_column :channels, :youtube_channel_id, :video_platform_channel_id
    rename_column :videos, :youtube_video_id, :video_platform_video_id
    rename_table :youtube_quota_days, :video_platform_quota_days
  end
end
