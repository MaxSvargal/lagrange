defmodule Gatehouse.OpenSpec.ChangeShape do
  @moduledoc """
  A directory under `changes/` is an active change, or it is a defect:
  `openspec list` reads that listing, so a directory with no `.openspec.yaml`
  behind it reports as work in flight that nobody proposed. A directory
  holding only screenshots is usually a test that wrote into a change by a
  constant path after the change was archived; anything else is a change
  someone started and did not finish, so look before deleting it.
  An open task naming a tier `openspec: [tiers:]` does not list is a defect of
  the tree too (`verification/FR-9144`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @impl true
  def findings(root),
    do: tree_findings(Tree.load(root)) ++ Gatehouse.OpenSpec.TaskTiers.findings(root)

  @doc "The strays of an already read `tree`."
  @spec tree_findings(Tree.t()) :: [Finding.t()]
  def tree_findings(%Tree{} = tree) do
    known = MapSet.new(tree.changes, & &1.id)
    changes = Tree.changes_dir(tree.dir)

    for stray <- tree.entries, not MapSet.member?(known, stray) do
      %Finding{
        rule: "change shape",
        file: Path.join(changes, stray) <> "/",
        message: describe(tree.root, changes, stray)
      }
    end
  end

  defp describe(root, changes, stray) do
    dir = Path.join(changes, stray)

    case root |> Path.join(dir) |> File.ls!() |> Enum.sort() do
      ["screenshots"] ->
        "holds no .openspec.yaml, only screenshots a test wrote: rm -rf #{dir}"

      [] ->
        "holds no .openspec.yaml and is empty: rmdir #{dir}"

      contents ->
        "holds no .openspec.yaml, so `openspec list` reports it as an active change; " <>
          "it holds #{Enum.join(contents, ", ")}"
    end
  end
end
