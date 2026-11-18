defmodule Gatehouse.OpenSpec.Locks do
  @moduledoc """
  The locks each open change's contract implies. A resource it lists with
  `operation: modified` or `removed` takes an exclusive shape lock, an
  added one none (`verification/FR-1025`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{InferredDependencies, Tree}

  @type kind :: :shape
  @type lock :: %{change: String.t(), resource: String.t(), kind: kind(), why: String.t() | nil}
  @type t :: %{locks: [lock()]}

  @doc "The locks of `tree`'s open changes; with `only` not empty, the locks of those changes."
  @spec build(Tree.t(), keyword(), [String.t()]) :: t()
  def build(%Tree{} = tree, settings, only \\ []) do
    locks =
      for change <- tree.changes,
          only == [] or change.id in only,
          lock <- locks(change.id, InferredDependencies.contract(tree, change, settings)),
          do: lock

    %{locks: locks}
  end

  defp locks(id, contract) do
    for %{"operation" => operation} = resource <- InferredDependencies.resources(contract),
        operation in ["modified", "removed"],
        do: %{change: id, resource: resource["module"], kind: :shape, why: operation}
  end

  @doc "`locks` as `:text` or `:json`."
  @spec render(t(), :text | :json) :: String.t()
  def render(locks, :json), do: JSON.encode!(locks)

  def render(%{locks: []}, :text), do: "locks: none"

  def render(%{locks: locks}, :text) do
    Enum.map_join(locks, "\n", &"#{&1.kind}  #{&1.change}  #{&1.resource}#{why(&1.why)}")
  end

  defp why(nil), do: ""
  defp why(why), do: "  (#{why})"
end
