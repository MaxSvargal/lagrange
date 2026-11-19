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

  scope "/", LagrangeConsoleWeb do
    pipe_through :browser

    get "/sign-in", SessionController, :new
    post "/sign-in", SessionController, :create
    delete "/sign-out", SessionController, :delete
  end

  scope "/", LagrangeConsoleWeb do
    pipe_through [:browser, :operator]

    live_session :operator, on_mount: [{OperatorAuth, :require_operator}] do
      live "/", MachinesLive, :index
      live "/machines", MachinesLive, :index
    end
  end
end
