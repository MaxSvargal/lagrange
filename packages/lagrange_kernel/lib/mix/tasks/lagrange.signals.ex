defmodule Mix.Tasks.Lagrange.Signals do
  use Boundary, classify_to: Lagrange.Outbox
  @shortdoc "Lists each signal listener with its emitter, domains and commit point"

  @moduledoc """
  Lists every `Ash.Signals` listener with its emitter, both domains, its
  delivery and its commit point (`platform/FR-122`), one tab-separated row
  each, reading the resources of every `ash_domains` the project and its
  dependencies configure:

      mix lagrange.signals
      mix lagrange.signals --check

  `--check` fails on an inline listener whose domain differs from its
  emitter's, outside the allowance `ops/baselines/signal_listeners.tsv`
  (`listener<TAB>emitter<TAB>reason`), and on an allowance line no finding
  matches, so the allowance only shrinks.
  """
  use Mix.Task

  alias Lagrange.Outbox.SignalListing

  @allowance "ops/baselines/signal_listeners.tsv"
  @requirements ["compile"]

  @impl Mix.Task
  def run(argv) do
    rows = SignalListing.rows(resources())

    case argv do
      [] -> Mix.shell().info(String.trim_trailing(SignalListing.format(rows)))
      ["--check"] -> check(rows)
      _other -> Mix.raise("usage: mix lagrange.signals [--check]")
    end
  end

  defp check(rows) do
    case SignalListing.check(rows, allowance(Path.join(root(), @allowance))) do
      :ok ->
        Mix.shell().info("lagrange.signals: no inline listener crosses a domain")

      {:error, lines} ->
        Enum.each(lines, fn line -> Mix.shell().error(line) end)
        Mix.raise("lagrange.signals: #{length(lines)} finding(s); see #{@allowance}")
    end
  end

  defp resources do
    apps = [Mix.Project.config()[:app] | Map.keys(Mix.Project.deps_paths())]

    for app <- apps,
        _loaded = Application.load(app),
        domain <- Application.get_env(app, :ash_domains, []),
        resource <- Ash.Domain.Info.resources(domain),
        uniq: true,
        do: resource
  end

  defp root do
    case Mix.Project.config()[:build_path] do
      nil -> File.cwd!()
      build -> build |> Path.expand() |> Path.dirname()
    end
  end

  defp allowance(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            not String.starts_with?(line, "#"),
            [listener, emitter | _reason] = String.split(line, "\t"),
            into: MapSet.new(),
            do: {listener, emitter}

      {:error, :enoent} ->
        MapSet.new()
    end
  end
end
