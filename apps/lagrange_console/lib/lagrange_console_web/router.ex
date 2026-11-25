defmodule LagrangeConsoleWeb.Router do
  @moduledoc "The console's routes (`monitoring-console/FR-032`): every page open, the host's basic auth in front; the ingest under its source token."
  use LagrangeConsoleWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug LagrangeConsoleWeb.Locale
    plug :fetch_live_flash
    plug :put_root_layout, html: {LagrangeConsoleWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  forward "/observe/v1", Lagrange.Observability.Ingest

  scope "/", LagrangeConsoleWeb do
    pipe_through :browser

    post "/project", Scope, :pick
    post "/range", Scope, :pick_range

    live_session :console,
      on_mount: [LagrangeConsoleWeb.Locale, {LagrangeConsoleWeb.Scope, :default}] do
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
