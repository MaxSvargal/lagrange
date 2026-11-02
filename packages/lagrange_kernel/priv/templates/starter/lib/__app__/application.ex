defmodule MyApp.Application do
  @moduledoc "MyApp's supervision tree: the platform, over its repo."
  use Application

  @impl Application
  def start(_type, _args) do
    children = [{Lagrange.Platform, product: MyApp.Product}]
    Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.Supervisor)
  end
end
