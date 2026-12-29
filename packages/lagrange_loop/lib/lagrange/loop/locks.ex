defmodule Lagrange.Loop.Locks do
  @moduledoc """
  The shape marks a change's contract implies (`coding-loop/FR-016`):
  `shape:<Module>` for each resource listed `modified` or `removed`. A loop
  records them for its finish `shape` commands and the lease check; no
  mark keeps a run, an answer or a claim from starting: overlapping work
  merges at the serial landing.
  """
  @moduledoc tier: :internal

  @type lock :: String.t()

  @doc "The shape marks of a contract's `keys`."
  @spec of(map() | nil) :: [lock()]
  def of(keys) do
    for %{"module" => mod, "operation" => op} <- resources(keys),
        op in ["modified", "removed"],
        uniq: true,
        do: "shape:" <> mod
  end

  @doc "The keys of the change's contract, or of its proposed contract, or `nil`."
  @spec contract_keys(Path.t(), Path.t(), keyword()) :: map() | nil
  def contract_keys(root, dir, settings) do
    ["contract.yaml" | List.wrap(settings[:proposed_contract])]
    |> Enum.map(&Path.join([root, dir, &1]))
    |> Enum.find_value(fn path ->
      with {:ok, text} <- Gatehouse.SourceCache.read(path),
           {:ok, %{keys: keys}} <- Gatehouse.OpenSpec.Contract.parse(text) do
        keys
      else
        _ -> nil
      end
    end)
  end

  @doc "The resources a contract's `keys` list, each a map with `module` and `operation`."
  @spec resources(map() | nil) :: [map()]
  def resources(%{"resources" => list}) when is_list(list),
    do: for(%{"module" => m} = r <- list, is_binary(m), do: Map.put_new(r, "operation", nil))

  def resources(_), do: []
end
