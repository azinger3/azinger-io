Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  scope "/channels" do
    root "watcher#index", as: :channels
    get "login", to: "passkeys#login", as: :channels_login
    delete "logout", to: "passkeys#logout", as: :channels_logout
    get "register", to: "passkeys#register", as: :channels_register
    post "passkeys/registration/options", to: "passkeys#registration_options", as: :channels_registration_options
    post "passkeys/registration", to: "passkeys#create_registration", as: :channels_registration
    post "passkeys/login/options", to: "passkeys#login_options", as: :channels_login_options
    post "passkeys/login", to: "passkeys#create_login", as: :channels_passkey_login
    post "admin/invitations", to: "invitations#create", as: :channels_invitations
    get "settings", to: "watcher#settings", as: :channels_settings
    patch "settings", to: "watcher#update_settings"
    post "settings/channels", to: "watcher#add_channel", as: :channels_add_channel
    get "admin", to: "watcher#admin", as: :channels_admin
    post "admin/request", to: "watcher#video_platform_request", as: :channels_video_platform_request
    post "admin/request/:id/import", to: "watcher#import_request", as: :channels_import_request
    post "admin/channels/:id/sync", to: "watcher#sync_channel", as: :channels_sync_channel
    get "manifest.json", to: "preview_pwa#manifest", as: :channels_manifest
    get "service-worker.js", to: "preview_pwa#service_worker", as: :channels_service_worker
  end

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end
