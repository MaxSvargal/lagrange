defmodule LagrangeConsoleWeb.Router do
  @moduledoc "The console's routes: the sign-in page, then every page behind the operator check."
  use LagrangeConsoleWeb, :router

  alias LagrangeConsoleWeb.OperatorAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {LagrangeConsoleWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug OperatorAuth, :fetch_actor
  end

  pipeline :operator do
    plug OperatorAuth, :require_operator
  end

  forward "/observe/v1", Lagrange.Observability.Ingest

  scope "/", LagrangeConsoleWeb do
    pipe_through :browser

    get "/sign-in", SessionController, :new
    post "/sign-in", SessionController, :create
    delete "/sign-out", SessionController, :delete

    live_session :enroll do
      live "/enroll", EnrollLive, :new
    end
  end

  scope "/", LagrangeConsoleWeb do
    pipe_through [:browser, :operator]

    post "/project", Scope, :pick

    live_session :operator,
      on_mount: [{OperatorAuth, :require_operator}, {LagrangeConsoleWeb.Scope, :default}] do
      live "/", OverviewLive, :index
      live "/machines", MachinesLive, :index
      live "/machines/:name", MachinesLive, :show
      live "/waiting", WaitingLive, :index
      live "/changes", ChangesLive, :index
      live "/gates", GatesLive, :index
      live "/spend", SpendLive, :index
      live "/delivery", DeliveryLive, :index
      live "/metrics", MetricsLive, :index
    end
  end
end
