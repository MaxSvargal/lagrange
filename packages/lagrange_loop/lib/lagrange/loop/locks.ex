defmodule Lagrange.Loop.Locks do
  @moduledoc """
  The locks a change's contract implies (`coding-loop/FR-016`, after
  `verification/FR-1025`): `shape:<Module>` for each resource listed
  `modified` or `removed`, `migration` when any resource is listed
  `added`, `modified` or `removed`, and `exclusive` for a change whose
  metadata reads `exclusive: true`. Two lock sets conflict on a shared
  lock, and `exclusive` conflicts with any live loop.
  """
  @moduledoc tier: :internal

  @type lock :: String.t()

  @doc "The locks of a contract's `keys` and the change's `exclusive:` flag."
  @spec of(map() | nil, boolean()) :: [lock()]
  def of(keys, exclusive? \\ false) do
    resources = resources(keys)

    shapes =
      for %{"module" => mod, "operation" => op} <- resources,
          op in ["modified", "removed"],
          do: "shape:" <> mod

    migration =
      if Enum.any?(resources, &(&1["operation"] in ["added", "modified", "removed"])),
        do: ["migration"],
        else: []

    exclusive = if exclusive?, do: ["exclusive"], else: []
    Enum.uniq(shapes ++ migration ++ exclusive)
  end

  @doc "The locks of the change at `dir` (relative to `root`), from its contract and metadata."
  @spec of_change(Path.t(), map(), keyword()) :: [lock()]
  def of_change(root, change, settings) do
    exclusive? = Gatehouse.OpenSpec.Metadata.text(change.metadata, "exclusive") == "true"
    of(contract_keys(root, change.dir, settings), exclusive?)
  end

  @doc "The keys of the change's contract, or of its proposed contract, or `nil`."
  @spec contract_keys(Path.t(), Path.t(), keyword()) :: map() | nil
  def contract_keys(root, dir, settings) do
    ["contract.yaml" | List.wrap(settings[:proposed_contract])]
    |> Enum.map(&Path.join([root, dir, &1]))
    |> Enum.find_value(fn path ->
      with {:ok, text} <- File.read(path),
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

  @doc """
  The first conflict between `locks` and the `held` ones, `{lock, holder}`,
  or `nil`. `held` is a list of `{holder, locks}`.
  """
  @spec conflict([lock()], [{term(), [lock()]}]) :: {lock(), term()} | nil
  def conflict(locks, held) do
    Enum.find_value(held, fn {holder, theirs} ->
      cond do
        "exclusive" in theirs -> {"exclusive", holder}
        "exclusive" in locks -> {"exclusive", holder}
        lock = Enum.find(locks, &(&1 in theirs)) -> {lock, holder}
        true -> nil
      end
    end)
  end

  @doc "Whether a landing's diff `paths` touch one of the `migration_paths` prefixes."
  @spec migrates?([Path.t()], [Path.t()]) :: boolean()
  def migrates?(paths, migration_paths) do
    Enum.any?(paths, fn path ->
      Enum.any?(migration_paths, fn prefix ->
        path == prefix or String.starts_with?(path, String.trim_trailing(prefix, "/") <> "/") or
          String.contains?(path, "/" <> String.trim_trailing(prefix, "/") <> "/")
      end)
    end)
  end

  @doc "How `status` names a lock."
  @spec describe(lock()) :: String.t()
  def describe("shape:" <> mod), do: "the shape lock of #{mod}"
  def describe("migration"), do: "the migration lock"
  def describe("exclusive"), do: "an exclusive run"
end
