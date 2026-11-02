defmodule MyApp.Application do
  @moduledoc "MyApp's supervision tree: the platform's children over its repo."
  use Application

  @impl Application
  def start(_type, _args) do
    Supervisor.start_link(children(), strategy: :one_for_one, name: MyApp.Supervisor)
  end

  defp children do
    if Application.get_env(:my_app, :start_platform?, true) do
      :ok = Lagrange.Platform.Application.boot!()

      Lagrange.Platform.Application.children(
        MyApp.Repo,
        Application.fetch_env!(:my_app, :ash_domains)
      )
    else
      []
    end
  end
end
