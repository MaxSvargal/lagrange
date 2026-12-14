defmodule Mix.Tasks.Gatehouse.Passed.Record do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Records a gate's pass for HEAD, for a product whose gate is a mix alias"
  @moduledoc """
  Records a full pass of `gate` at `HEAD`, as `Gatehouse.Gates.record_commit/3`
  does for a gate Gatehouse runs, and exits 1 recording nothing when the tree
  is dirty (`testing/FR-1191`). A product whose `precommit` or `prepush` is a
  mix alias ends the alias with it, or wraps the alias with
  `Gatehouse.GateAlias.wrap/2` from `priv/mix/gate_alias.exs`
  (`testing/FR-1227`), so the pre-push hook finds the pass.

  `precommit` is a verdict on the working tree it checked, as a green
  `mix precommit` that Gatehouse runs records it (`testing/FR-1113`): it is
  recorded on a dirty tree too, and the commit of that tree finds it.

      aliases: [precommit: ["test", "gatehouse.passed.record precommit"]]
  """
  use Mix.Task

  @impl Mix.Task
  def run(["precommit"]) do
    root = Gatehouse.Config.root()

    case Gatehouse.Gates.tree_hash(root) do
      nil ->
        Mix.shell().error("precommit: the steps passed but no pass was recorded: no git tree")
        exit({:shutdown, 1})

      tree ->
        :ok = Gatehouse.Gates.record_pass(root, tree)
        Mix.shell().info("precommit: pass recorded on tree #{String.slice(tree, 0, 12)}")
    end
  end

  def run([gate]) do
    root = Gatehouse.Config.root()

    case Gatehouse.Gates.record_commit(gate, Gatehouse.Gates.clean_head(root), root) do
      :recorded ->
        Mix.shell().info("#{gate}: pass recorded")

      {:dirty, _} ->
        Mix.shell().error(
          "#{gate}: the steps passed but no pass was recorded: the tree has a tracked file changed or no commit; commit it and run `mix #{gate}` again"
        )

        exit({:shutdown, 1})
    end
  end

  def run(_argv), do: Mix.raise("Usage: mix gatehouse.passed.record <gate>")
end
