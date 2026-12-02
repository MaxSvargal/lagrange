defmodule Mix.Tasks.Gatehouse.Tier do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Holds a product's internal framework references under a ceiling"

  @moduledoc """
  Counts the framework modules a product names that are neither public nor
  extension tier, against the count its ceiling file holds
  (`testing/FR-293`). From the product's root:

      mix gatehouse.tier --ceiling openspec/internal-framework-references.ceiling

  Fails when the count rises past the ceiling, naming each newly named
  module and its file, or when the ceiling file is missing. A lower count
  passes and prints the ceiling to commit.

      mix gatehouse.tier --consumers   # the untagged modules this product names, and where
      mix gatehouse.tier --surface     # each public and extension module, by package (`platform/FR-088`)
      mix gatehouse.tier --points      # each extension point the compiled packages declare (`platform/FR-268`)
      mix gatehouse.tier --points --json --search TEXT   # as a JSON list, keeping rows whose name, id or title holds TEXT

  The points listing prints the extension contract version first, on
  standard error under `--json` so standard output stays one JSON list.

  It prints and changes nothing (`platform/FR-092`).
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} =
      OptionParser.parse!(argv,
        strict: [
          ceiling: :string,
          consumers: :boolean,
          surface: :boolean,
          points: :boolean,
          json: :boolean,
          search: :string
        ]
      )

    cond do
      opts[:points] -> points(opts)
      opts[:surface] -> IO.puts(Gatehouse.Tier.surface_report())
      opts[:consumers] -> IO.puts(Gatehouse.Tier.consumers_report(Gatehouse.Config.root()))
      true -> check(opts[:ceiling] || Mix.raise("mix gatehouse.tier needs --ceiling <file>"))
    end
  end

  defp points(opts) do
    {version, body} = Gatehouse.Tier.points_report(Gatehouse.Config.root(), opts)
    IO.puts(if(opts[:json], do: :stderr, else: :stdio), version)
    IO.puts(body)
  end

  defp check(ceiling) do
    case Gatehouse.Tier.verdict(Gatehouse.Config.root(), ceiling) do
      {:ok, report} ->
        IO.puts(report)

      {:error, report} ->
        IO.puts(report)
        exit({:shutdown, 1})
    end
  end
end
