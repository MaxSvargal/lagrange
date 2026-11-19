defmodule Gatehouse.OpenSpec.Locks do
  @moduledoc """
  The locks each open change's contract implies. A resource it lists with
  `operation: modified` or `removed` takes an exclusive shape lock, an
  added one none (`verification/FR-1025`). A resource it lists under
  `writes:` takes a shared write lock; a shape lock and a write lock on
  one resource conflict when neither change reaches the other through
  `depends_on`, and two write locks never do (`verification/FR-1032`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{ArchiveIndex, InferredDependencies, Roadmap, Tree}

  @type kind :: :shape | :write
  @type lock :: %{change: String.t(), resource: String.t(), kind: kind(), why: String.t() | nil}
  @type conflict :: %{changes: [String.t()], resource: String.t()}
  @type t :: %{locks: [lock()], conflicts: [conflict()]}

  @doc """
  The locks of `tree`'s open changes and their conflicts; with `only` not
  empty, the locks of those changes and the conflicts that name one of them.
  """
  @spec build(Tree.t(), keyword(), [String.t()]) :: t()
  def build(%Tree{} = tree, settings, only \\ []) do
    all =
      for change <- tree.changes,
          lock <- locks(change.id, InferredDependencies.contract(tree, change, settings)),
          do: lock

    shown? = &(only == [] or &1 in only)

    conflicts =
      for %{changes: changes} = conflict <- conflicts(tree, all),
          Enum.any?(changes, shown?),
          do: conflict

    %{locks: Enum.filter(all, &shown?.(&1.change)), conflicts: conflicts}
  end

  defp locks(id, contract) do
    shapes =
      for %{"operation" => operation} = resource <- InferredDependencies.resources(contract),
          operation in ["modified", "removed"],
          do: %{change: id, resource: resource["module"], kind: :shape, why: operation}

    writes =
      for %{"module" => module} = write <- List.wrap(contract["writes"]),
          is_binary(module),
          do: %{change: id, resource: module, kind: :write, why: reason(write["reason"])}

    shapes ++ writes
  end

  defp reason(reason) when is_binary(reason), do: reason
  defp reason(_), do: nil

  defp conflicts(_tree, []), do: []

  defp conflicts(tree, locks) do
    graph = Roadmap.graph(tree, ArchiveIndex.changes(tree.root), rule: :archived)

    reached =
      Map.new(Enum.uniq(Enum.map(locks, & &1.change)), &{&1, Roadmap.reachable(graph, &1)})

    ordered? = &(MapSet.member?(reached[&1], &2) or MapSet.member?(reached[&2], &1))

    for %{kind: :shape} = shape <- locks,
        %{kind: :write} = write <- locks,
        shape.resource == write.resource,
        shape.change != write.change,
        not ordered?.(shape.change, write.change),
        uniq: true,
        do: %{changes: Enum.sort([shape.change, write.change]), resource: shape.resource}
  end

  @doc "`locks` as `:text` or `:json`."
  @spec render(t(), :text | :json) :: String.t()
  def render(locks, :json), do: JSON.encode!(locks)

  def render(%{locks: []}, :text), do: "locks: none"

  def render(%{locks: locks, conflicts: conflicts}, :text) do
    rows =
      Enum.map(locks, &"#{&1.kind}  #{&1.change}  #{&1.resource}#{why(&1.why)}") ++
        Enum.map(conflicts, &"conflict  #{Enum.join(&1.changes, "  ")}  #{&1.resource}")

    Enum.join(rows, "\n")
  end

  defp why(nil), do: ""
  defp why(why), do: "  (#{why})"
end
