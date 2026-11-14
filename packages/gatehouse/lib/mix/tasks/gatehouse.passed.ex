defmodule Mix.Tasks.Gatehouse.Passed do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Exits 0 when a gate's full clean pass is recorded for a commit"
  @moduledoc """
  Reads `_build/<gate>.passed` and exits 0 when it records a full pass of
  `gate` on a clean tree at `commit`, else exits 1 naming `mix <gate>`
  (`testing/FR-940`). It runs no step, so the pre-push hook calls it.

      mix gatehouse.passed prepush <commit>
  """
  use Mix.Task

  @impl Mix.Task
  def run([gate, commit]) do
    root = Gatehouse.Config.root()

    if Gatehouse.Gates.passed?(gate, commit, root) do
      Mix.shell().info("#{gate}: passed on #{commit}")
    else
      Mix.shell().error(
        "#{gate} has no recorded pass on #{commit}; run `mix #{gate}` on a clean tree at it, or import a pass proven on a loop host with `mix gatehouse.passed.import #{gate} #{commit} --from <ssh-target>:<checkout-path>`, then push again" <>
          alias_gate(gate)
      )

      exit({:shutdown, 1})
    end
  end

  def run(_argv), do: Mix.raise("Usage: mix gatehouse.passed <gate> <commit>")

  # A gate the product defines as a mix alias records its pass only through
  # its last step (`testing/FR-1286`).
  defp alias_gate(gate) do
    case Gatehouse.AliasCheck.status(Mix.Project.config(), gate) do
      {:missing, how} ->
        ". The `#{gate}` alias of mix.exs #{how}, so no run of it records a pass: " <>
          Gatehouse.AliasCheck.fix(gate)

      :recorded ->
        ". The `#{gate}` alias of mix.exs records it with its last step `gatehouse.passed.record #{gate}`"

      _gatehouse_or_none ->
        ""
    end
  end
end
