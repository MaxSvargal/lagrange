defmodule Mix.Tasks.Lagrange.Signals do
  use Boundary, classify_to: Lagrange.Outbox
  @shortdoc "Lists each signal listener with its emitter, domains and commit point"

  @moduledoc """
  Lists every `Ash.Signals` listener with its emitter, both domains, its
  delivery and its commit point (`platform/FR-122`), one tab-separated row
  each, reading the resources of every `ash_domains` the project and its
  dependencies configure:

      mix lagrange.signals
  """
  use Mix.Task

  alias Lagrange.Outbox.SignalListing

  @requirements ["compile"]

  @impl Mix.Task
  def run(argv) do
    case argv do
      [] -> Mix.shell().info(String.trim_trailing(SignalListing.format(rows())))
      _other -> Mix.raise("usage: mix lagrange.signals")
    end
  end

  defp rows, do: SignalListing.rows(resources())

  defp resources do
    apps = [Mix.Project.config()[:app] | Map.keys(Mix.Project.deps_paths())]

    for app <- apps,
        _loaded = Application.load(app),
        domain <- Application.get_env(app, :ash_domains, []),
        resource <- Ash.Domain.Info.resources(domain),
        uniq: true,
        do: resource
  end
end
