Rails.application.config.session_store :cookie_store,
  key: "_channels_session_v2", path: "/channels", httponly: true, same_site: :lax,
  secure: Rails.env.production?
