defmodule Mix.Tasks.Lagrange.Maintain do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Proposes ratchet, dependency, map and dead-code updates on a local branch"
  @moduledoc """
  Creates the local branch `maintenance/<date>` and commits each step of the
  maintenance pass that passes the gate, one commit per step, through
  `Gatehouse.Maintain` (`testing/FR-302`). It never pushes or merges; the
  product chooses when to run it. The summary is also written under
  `_build/maintenance/`.

      mix lagrange.maintain
      mix lagrange.maintain --json   # the summary as one JSON object
  """
  @moduledoc tier: :public

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: [json: :boolean])

    case {Gatehouse.Maintain.run(Gatehouse.Config.root()), opts[:json]} do
      {{:ok, summary}, true} -> Mix.shell().info(JSON.encode!(summary))
      {{:ok, summary}, _text} -> Mix.shell().info(Gatehouse.Maintain.text(summary))
      {{:error, reason}, _json} -> Mix.raise("lagrange.maintain: " <> reason)
    end
  end
end
