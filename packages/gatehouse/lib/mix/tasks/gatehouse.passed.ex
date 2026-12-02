defmodule Mix.Tasks.Gatehouse.Passed do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Exits 0 when a gate's full clean pass is recorded for a commit"
  @moduledoc """
  Reads `_build/<gate>.passed` and exits 0 when it records a full pass of
  `gate` on a clean tree at `commit`, else exits 1 naming `mix <gate>`
  (`testing/FR-940`). When the loaded project defines `gate` as an alias that
  records no pass, the message names the missing step (`testing/FR-1286`);
  otherwise, when the project's `mix.exs` holds such an alias, the message
  names its line and the step to append (`testing/FR-1226`). A row in another
  worktree of the same repository counts when its tree is `commit`'s tree here and
  this checkout is clean, and the answer names that worktree (`testing/FR-1411`).
  It runs no step, so the pre-push hook calls it.

      mix gatehouse.passed prepush <commit>
  """
  use Mix.Task

  @impl Mix.Task
  def run([gate, commit]) do
    root = Gatehouse.Config.root()

    with false <- Gatehouse.Gates.passed?(gate, commit, root),
         {:error, reason} <- Gatehouse.PassImport.sibling(gate, commit, root) do
      Mix.shell().error(message(gate, commit, root) <> if(reason, do: " (#{reason})", else: ""))

      exit({:shutdown, 1})
    else
      true -> Mix.shell().info("#{gate}: passed on #{commit}")
      {:ok, worktree} -> Mix.shell().info("#{gate}: passed on #{commit}, recorded in #{worktree}")
    end
  end

  def run(_argv), do: Mix.raise("Usage: mix gatehouse.passed <gate> <commit>")

  defp message(gate, commit, root) do
    case alias_gate(gate) do
      "" -> refusal(gate, commit, Gatehouse.AliasFinding.finding(gate, root))
      alias_note -> refusal(gate, commit, nil) <> alias_note
    end
  end

  defp refusal(gate, commit, nil) do
    "#{gate} has no recorded pass on #{commit}; run `mix #{gate}` on a clean tree at it, or import a pass proven on a loop host with `mix gatehouse.passed.import #{gate} #{commit} --from <ssh-target>:<checkout-path>`, then push again"
  end

  defp refusal(gate, commit, finding) do
    "#{gate} has no recorded pass on #{commit}: #{finding}, run `mix #{gate}` on a clean tree at it, then push again"
  end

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
