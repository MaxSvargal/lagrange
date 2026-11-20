defmodule LagrangeConsole.Application do
  @moduledoc "The console's supervision tree: the platform over its repo, then the endpoint."
  use Application

  @impl Application
  def start(_type, _args) do
    children = [
      {Lagrange.Platform, product: LagrangeConsole.Product},
      LagrangeConsoleWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: LagrangeConsole.Supervisor)
  end
end
