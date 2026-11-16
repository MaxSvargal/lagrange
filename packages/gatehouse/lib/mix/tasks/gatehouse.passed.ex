defmodule Mix.Tasks.Gatehouse.Passed do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Exits 0 when a gate's full clean pass is recorded for a commit"
  @moduledoc """
  Reads `_build/<gate>.passed` and exits 0 when it records a full pass of
  `gate` on a clean tree at `commit`, else exits 1 naming `mix <gate>`
  (`testing/FR-940`). When the project's `mix.exs` holds an alias of `gate` that
  records no pass, the message names its line and the step to append
  (`testing/FR-1226`). It runs no step, so the pre-push hook calls it.

      mix gatehouse.passed prepush <commit>
  """
  use Mix.Task

  @impl Mix.Task
  def run([gate, commit]) do
    root = Gatehouse.Config.root()

    if Gatehouse.Gates.passed?(gate, commit, root) do
      Mix.shell().info("#{gate}: passed on #{commit}")
    else
      Mix.shell().error(refusal(gate, commit, Gatehouse.AliasFinding.finding(gate, root)))

      exit({:shutdown, 1})
    end
  end

  def run(_argv), do: Mix.raise("Usage: mix gatehouse.passed <gate> <commit>")

  defp refusal(gate, commit, nil) do
    "#{gate} has no recorded pass on #{commit}; run `mix #{gate}` on a clean tree at it, or import a pass proven on a loop host with `mix gatehouse.passed.import #{gate} #{commit} --from <ssh-target>:<checkout-path>`, then push again"
  end

  defp refusal(gate, commit, finding) do
    "#{gate} has no recorded pass on #{commit}: #{finding}, run `mix #{gate}` on a clean tree at it, then push again"
  end
end
