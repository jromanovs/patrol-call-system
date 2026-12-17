Rails.application.routes.draw do
  # Health check for the deployment proxy: 200 when the application boots.
  get "up" => "rails/health#show", as: :rails_health_check
  # CRW-01: the app manifest, so the crew screen installs on a phone.
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # CRW-04: the service worker that shows the crew's notices.
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  # CRW-01: the Home Screen icon by the names an iPhone asks for itself.
  get "apple-touch-icon" => "touch_icons#show", constraints: { format: "png" }
  get "apple-touch-icon-precomposed" => "touch_icons#show", constraints: { format: "png" }
  # API-11: what Traccar Client sends, open to it (BR-13).
  match "traccar" => "traccar#create", via: %i[ get post ], as: :traccar
  # AUTH-08: what the search engines may read, and the page they may list.
  get "robots.txt" => "search_engines#robots", format: false
  get "sitemap.xml" => "search_engines#sitemap", format: false, defaults: { format: :xml }, as: :sitemap

  # The errors of production, for the administrator only (ErrorPagesController).
  mount SolidErrors::Engine, at: "/errors"

  resource :session, only: %i[ new create destroy ]
  # #317: the sign-in page at an address of each language, which a search
  # engine finds without naming a language (AUTH-08). The page tells which
  # languages there are, as they are offered to the users (USR-10).
  get ":locale/session/new" => "sessions#new", as: :language_session
  get "captcha" => "captcha#challenge", as: :captcha_challenge
  get "auth/google_oauth2/callback" => "google_sessions#create"
  get "auth/failure" => "google_sessions#failure"

  root "board#index"
  resource :call_cleanup, path: "calls/cleanup", only: %i[ new create ]
  # EXP-01, EXP-02: the call-outs of partners, a view of the screen of calls.
  get "calls/partners" => "call_outs#index", as: :call_outs
  resources :calls, only: %i[ index show new create edit update destroy ] do
    resource :dispatch, only: %i[ new create ]
    resource :acceptance, only: :create
    resource :arrival, only: :create
    resource :closing, only: %i[ new create ]
    # #178: the crew reports the result while the dispatcher closes the call.
    resource :report, only: %i[ new create ]
    resource :cancellation, only: %i[ new create ]
    # UPD-14 … UPD-16: the further cars of a call and their own steps.
    resources :backups, only: %i[ new create ] do
      member do
        post :accept
        post :arrive
        post :release
      end
    end
    # UPD-13: a crew's SOS is seen by a dispatcher.
    resource :acknowledgement, only: :create
    resources :photos, only: %i[ create show ], controller: "call_photos"
    # HND-01 ... HND-08: the handovers of the call to partners, and the
    # answer to one a partner handed over.
    resources :handovers, only: %i[ new create ] do
      resource :withdrawal, only: %i[ new create ], controller: "handover_withdrawals"
      resource :result, only: :update, controller: "handover_results"
    end
    resource :handover_acceptance, only: :create
    resource :handover_refusal, only: %i[ new create ]
  end
  resources :guarded_sites, path: "sites" do
    # #174: the sites that match what is typed in the form of a new call.
    get :search, on: :collection
    # FIL-01: the pictures of a site.
    resources :pictures, only: %i[ create show destroy ], controller: "site_files"
  end
  # #285: the pictures a partner gave with a site of its list, only shown.
  resources :partner_sites, path: "partner-sites", only: [] do
    resources :pictures, only: :show, controller: "site_files"
  end
  resources :addresses, only: :index
  resources :patrol_cars, path: "cars"
  resource :map, only: :show do
    # #168: the sites the map of the board draws from zoom 15.
    get :places
  end
  resource :crew, only: :show do
    # TRK-04: the crew's phone as the position source of its car.
    resource :position, only: :create, controller: "crew_positions"
    # ADD-12: the crew asks for help; the question first, then the signal.
    resource :sos, only: %i[ new create ], controller: "crew_sos"
  end
  resource :push_subscription, only: %i[ create destroy ]
  # TRK-01, TRK-02: the administrator's page of car tracking.
  resource :tracking, only: :show
  patch "tracking/cars/:patrol_car_id/source" => "trackings#choose_source", as: :tracking_car_source
  post "tracking/cars/:patrol_car_id/key" => "trackings#issue_key", as: :tracking_car_key
  # TRK-05, DEL-09: the administrator's settings — for how many months car
  # positions and calls are kept.
  resource :settings, only: :show
  patch "settings/positions" => "settings#keep_positions", as: :settings_positions
  patch "settings/calls" => "settings#keep_calls", as: :settings_calls
  # #199: after how many minutes the board marks a call that waits for a car.
  patch "settings/waits" => "settings#keep_waits", as: :settings_waits
  # #178: who closes a call.
  patch "settings/closer" => "settings#keep_closer", as: :settings_closer
  # #167: the format of the number of a site.
  patch "settings/site_numbers" => "settings#keep_site_numbers", as: :settings_site_numbers
  # EXT-06: whether a call from an external system sends the nearest free car.
  patch "settings/auto_dispatch" => "settings#keep_auto_dispatch", as: :settings_auto_dispatch
  # EXT-01: the programs that work with the API by a key of their own.
  resources :external_systems, path: "external-systems", except: :show do
    post :key, on: :member
  end
  # PRT-01 ... PRT-09: the partners, and the sites on the list of each.
  resources :partners, except: :show do
    post :key, on: :member
    resource :list, only: %i[ edit update ], controller: "partner_lists"
  end
  # EVT-06: the record of the exchange with the external systems.
  resources :exchange_records, path: "exchange", only: :index
  # STO-06, BR-13: the published map files, to signed-in users only, in the
  # pieces a browser asks for, as binary data (no compression of ranges); a
  # name never reused lets browsers keep each file.
  constraints(->(request) { Session.of_active_users.exists?(id: request.cookie_jar.signed[:session_id]) }) do
    mount Rack::Files.new(MapBuild::FOLDER.join("published").to_s,
                          { "cache-control" => "private, max-age=31536000, immutable" },
                          "application/octet-stream"), at: "/tiles"
  end
  resource :statistics, only: :show
  resources :users, except: :show do
    # USR-08: a new password for a user, set by the administrator.
    resource :password, only: %i[ edit update ], controller: "user_passwords"
  end
  resource :api_key, only: %i[ show create ]
  # USR-05, USR-06: a user's own page and the change of their password.
  resource :profile, only: :show do
    # USR-07: the user's own picture.
    resource :picture, only: %i[ edit update destroy ], controller: "profile_pictures" do
      post :gravatar
    end
    # #322: the sign-out of another device signed in to the account.
    resources :devices, only: :destroy, controller: "profile_devices"
  end
  get "users/:id/picture" => "user_pictures#show", as: :user_picture
  resource :password, path: "profile/password", only: %i[ edit update ]
  # USR-09: how the pages look for the user.
  resource :theme, path: "profile/theme", only: :update
  # USR-10: the language of the pages for the user.
  resource :language, path: "profile/language", only: :update

  # PRT-05: the address where the installation of a partner sends its messages.
  post "exchange/v1/messages" => "api/exchange#create", as: :exchange_messages
  get "exchange/v1/handovers" => "api/exchange#index", as: :exchange_handovers
  get "exchange/v1/handovers/:number" => "api/exchange#show", as: :exchange_handover

  # 4.2: the API, with the personal API key of the user (BR-13).
  namespace :api do
    namespace :v1, defaults: { format: :json } do
      resources :sites, except: %i[ new edit ]
      resources :patrol_cars, except: %i[ new edit ]
      resources :calls, except: %i[ new edit ]
      # API-06: the steps of a call; "dispatch" is a name Rails keeps for itself.
      post "calls/:id/dispatch" => "call_steps#send_car", as: :call_dispatch
      post "calls/:id/accept" => "call_steps#accept", as: :call_accept
      post "calls/:id/arrival" => "call_steps#arrive", as: :call_arrival
      post "calls/:id/close" => "call_steps#close", as: :call_close
      post "calls/:id/cancel" => "call_steps#cancel", as: :call_cancel
      resource :statistics, only: :show
      resources :addresses, only: :index
      # EXP-03: the call-outs of partners by pages.
      resources :handovers, only: :index
      # EVT-05: the events of the external system of the key.
      get "events" => "events#index", as: :events
    end
  end
end
