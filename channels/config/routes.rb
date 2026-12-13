Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  scope "/channels" do
    root "landing#index", as: :channels
    get "watch", to: "watcher#index", as: :channels_watch
    get "profiles", to: "profiles#index", as: :channels_profiles
    post "profiles/:id/select", to: "profiles#select", as: :channels_select_profile
    get "profiles/parent", to: "profiles#parent", as: :channels_parent
    post "profiles/parent", to: "profiles#unlock", as: :channels_unlock_parent
    get "pin/setup", to: "profiles#pin_setup", as: :channels_pin_setup
    post "pin/setup", to: "profiles#set_pin"
    post "profiles", to: "profiles#create", as: :channels_create_profile
    delete "profiles/:id", to: "profiles#destroy", as: :channels_delete_profile
    get "request", to: "family_requests#new", as: :channels_request
    post "request", to: "family_requests#create"
    get "developer/login", to: "developer#login", as: :channels_developer_login
    post "developer/login", to: "developer#create_session"
    delete "developer/logout", to: "developer#destroy_session", as: :channels_developer_logout
    get "developer", to: "developer#index", as: :channels_developer
    post "developer/requests/:id/invite", to: "developer#invite", as: :channels_developer_invite
    get "developer/families/:id", to: "developer#family", as: :channels_developer_family
    get "login", to: "passkeys#login", as: :channels_login
    post "login", to: "passkeys#preview_login"
    delete "logout", to: "passkeys#logout", as: :channels_logout
    get "register", to: "passkeys#register", as: :channels_register
    post "register", to: "passkeys#preview_register"
    post "passkeys/registration/options", to: "passkeys#registration_options", as: :channels_registration_options
    post "passkeys/registration", to: "passkeys#create_registration", as: :channels_registration
    post "passkeys/login/options", to: "passkeys#login_options", as: :channels_login_options
    post "passkeys/login", to: "passkeys#create_login", as: :channels_passkey_login
    get "pin/reset", to: "passkeys#reset_pin", as: :channels_pin_reset
    post "pin/reset/options", to: "passkeys#reset_options", as: :channels_pin_reset_options
    post "pin/reset/verify", to: "passkeys#reset_verify", as: :channels_pin_reset_verify
    get "preferences", to: "watcher#settings", as: :channels_settings
    patch "preferences", to: "watcher#update_settings"
    post "preferences/channels", to: "watcher#add_channel", as: :channels_add_channel
    post "preferences/suggestions/:id", to: "watcher#add_suggestion", as: :channels_add_suggestion
    get "preferences/search", to: "watcher#search_channels", as: :channels_search_channels
    post "preferences/search/import", to: "watcher#import_search_channel", as: :channels_import_search_channel
    get "imports/:id", to: "watcher#import_status", as: :channels_import_status
    get "tools", to: "watcher#admin", as: :channels_admin
    post "tools/request", to: "watcher#video_platform_request", as: :channels_video_platform_request
    post "tools/request/:id/import", to: "watcher#import_request", as: :channels_import_request
    post "tools/channels/:id/sync", to: "watcher#sync_channel", as: :channels_sync_channel
    get "manifest", to: "preview_pwa#manifest", as: :channels_manifest
    get "manifest.json", to: "preview_pwa#manifest"
    get "service-worker.js", to: "preview_pwa#service_worker", as: :channels_service_worker
  end

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end
