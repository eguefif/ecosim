defmodule EcosimWeb.Router do
  use EcosimWeb, :router

  import EcosimWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {EcosimWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
    plug EcosimWeb.Locale
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", EcosimWeb do
    pipe_through :browser

    get "/locale/:locale", LocaleController, :update
  end

  # Other scopes may use custom stacks.
  # scope "/api", EcosimWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:ecosim, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: EcosimWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", EcosimWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{EcosimWeb.UserAuth, :require_authenticated}, EcosimWeb.Locale] do
      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email
    end

    post "/users/update-password", UserSessionController, :update_password
  end

  scope "/", EcosimWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [{EcosimWeb.UserAuth, :mount_current_scope}, EcosimWeb.Locale] do
      live "/", HomeLive, :index
      live "/create-sim", CreateSimLive, :index
      live "/join-sim", JoinSimLive, :index

      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new

      scope "/sim", SimLive do
        live "/market/:sim_id", MarketLive, :index
        live "/join-market/:sim_id", MarketLive.JoinMarketSimLive, :index
        live "/demand/:sim_id", DemandLive, :index
        live "/join-demand/:sim_id", DemandLive.JoinDemandSimLive, :index
      end
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
