defmodule Mix.Tasks.Lagrange.Headless do
  use Boundary, classify_to: Lagrange.Platform.Starter
  @shortdoc "Loads the config with every listener and job queue off"

  @moduledoc """
  A requirement for a mix task that starts the application to do its work
  (`operators/FR-013`): loads the configuration, then turns `server` off on
  every configured endpoint and puts Oban in manual mode, which starts no
  queue or plugin while keeping the queues `AshOban` checks, in this VM
  only, so the task runs beside a running `mix phx.server`.

      @requirements ["lagrange.headless", "app.start"]

  A task that serves (`phx.server`) does not list it.
  """
  use Mix.Task

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.config")
    headless(apps())
  end

  @doc "Rewrites the environment of each of `apps`; returns the keys it changed."
  @spec headless([atom()]) :: [{atom(), atom()}]
  def headless(apps) do
    for app <- Enum.uniq(apps),
        {key, value} <- Application.get_all_env(app),
        changed = quiet(key, value),
        changed != value do
      Application.put_env(app, key, changed, persistent: true)
      {app, key}
    end
  end

  defp quiet(key, value) when is_atom(key) and is_list(value) do
    cond do
      not Keyword.keyword?(value) -> value
      endpoint?(key) and Keyword.has_key?(value, :server) -> Keyword.put(value, :server, false)
      oban?(key, value) -> Keyword.put(value, :testing, :manual)
      true -> value
    end
  end

  defp quiet(_key, value), do: value

  defp endpoint?(key), do: key |> Atom.to_string() |> String.ends_with?("Endpoint")

  defp oban?(Oban, _value), do: true

  defp oban?(_key, value),
    do: Keyword.has_key?(value, :repo) and Keyword.has_key?(value, :queues)

  defp apps do
    project = Mix.Project.config()

    ([project[:app] | Map.keys(Mix.Project.apps_paths() || %{})] ++
       Map.keys(Mix.Project.deps_paths()))
    |> Enum.reject(&is_nil/1)
  end
end
