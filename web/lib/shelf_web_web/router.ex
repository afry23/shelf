defmodule ShelfWebWeb.Router do
  use ShelfWebWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ShelfWebWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :authenticated do
    plug ShelfWebWeb.Auth, on_fail: :redirect
  end

  # A request from the script of a page that changes something: the CSRF token of the page, and the access token.
  pipeline :script do
    plug :fetch_session
    plug :protect_from_forgery
    plug ShelfWebWeb.Auth, on_fail: :status
  end

  pipeline :files do
    plug :fetch_session
    plug ShelfWebWeb.Auth, on_fail: :status
  end

  scope "/", ShelfWebWeb do
    get "/healthz", HealthController, :show
  end

  scope "/", ShelfWebWeb do
    pipe_through :browser

    get "/login", SessionController, :new
    post "/login", SessionController, :create
  end

  scope "/", ShelfWebWeb do
    pipe_through [:browser, :authenticated]

    live_session :default,
      on_mount: [{ShelfWebWeb.Auth, :require}, {ShelfWebWeb.JobsHook, :default}] do
      live "/", LibraryLive
      live "/library", LibraryLive
      live "/search", SearchLive
      live "/reading-list", ReadingListLive
      live "/reading-list/:id", TopicListLive
      live "/tags", TagsLive
      live "/review", ReviewLive
      live "/duplicates", DuplicatesLive
      live "/organize", OrganizeLive
      live "/stats", StatsLive
      live "/doctor", DoctorLive
      live "/jobs", JobsLive
      live "/tools", ToolsLive
      live "/trash", TrashLive
      live "/read/:id", ReaderLive
      live "/highlights", HighlightsLive
      live "/works/:id", WorkLive
    end
  end

  scope "/", ShelfWebWeb do
    pipe_through :script

    post "/files/:id/progress", ProgressController, :create
  end

  scope "/", ShelfWebWeb do
    pipe_through :files

    get "/files/:id", FileController, :file
    get "/files/:id/assets/*name", FileController, :asset
    get "/works/:id/cover", FileController, :cover
    get "/tools/notes-export", ExportController, :notes
    get "/works/:id/export.md", ExportController, :markdown
    get "/works/:id/citation/:format", ExportController, :citation
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:shelf_web, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: ShelfWebWeb.Telemetry
    end
  end
end
