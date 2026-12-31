defmodule Gatehouse.OpenSpec.AshVerify.Creep do
  @moduledoc """
  Scope creep: the facts in the DSL now, absent from the change's baseline
  and claimed by no line of its contract (`verification/FR-1078`). A key
  another change's contract claims, or that sits under a module another
  change adds, is reported under `foreign`; a kind of key the whole baseline
  lacks, seen under a module this contract does not name, under
  `vocabulary`. Neither is creep.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.AshVerify.Claims

  @type t :: %{items: [map()], foreign: [map()], vocabulary: [map()], known: boolean()}

  @doc """
  The creep of `actual` over `baseline`; with no baseline it is unknown.
  `opts` are the `foreign_claims` of `foreign_claims/1` and the `implicit` ids.
  """
  @spec measure(map(), map(), map() | nil, keyword()) :: t()
  def measure(_contract, _actual, nil, _opts),
    do: %{items: [], foreign: [], vocabulary: [], known: false}

  def measure(contract, actual, baseline, opts) do
    foreign = Keyword.get(opts, :foreign_claims, %{})
    implicit = MapSet.new(Keyword.get(opts, :implicit, []))
    mine = Claims.modules(contract)

    added =
      actual
      |> Map.keys()
      |> Enum.filter(&(declarable?(&1) and not implied?(&1, implicit)))
      |> MapSet.new()
      |> MapSet.difference(MapSet.new(Map.keys(baseline)))
      |> MapSet.difference(Claims.keys(contract))

    {theirs, rest} =
      Enum.split_with(added, fn key ->
        Map.has_key?(foreign, key) or
          (claimant(key, foreign) != nil and not MapSet.member?(mine, module_of(key)))
      end)

    unlearned = unlearned_kinds(actual, baseline, mine)
    {vocabulary, creep} = Enum.split_with(rest, &MapSet.member?(unlearned, kind_of(&1)))

    %{
      items:
        for(
          key <- Enum.sort(creep),
          do: item(key, "added to the DSL but not declared in contract.yaml")
        ),
      foreign: Enum.map(Enum.sort(theirs), &foreign_item(&1, foreign)),
      vocabulary: Enum.map(Enum.sort(vocabulary), &vocabulary_item/1),
      known: true
    }
  end

  @doc """
  Every key and added module another change's contract claims, as a map from
  the key (or `{:module, name}`) to the claiming changes.
  """
  @spec foreign_claims([{String.t(), map()}]) :: map()
  def foreign_claims(contracts) do
    for {owner, contract} <- contracts,
        key <- Enum.to_list(Claims.keys(contract)) ++ Claims.added_modules(contract),
        reduce: %{} do
      acc -> Map.update(acc, key, [owner], &Enum.uniq([owner | &1]))
    end
  end

  defp implied?(key, implicit),
    do: key in implicit or (key |> String.split("/") |> hd()) in implicit

  defp unlearned_kinds(actual, baseline, mine) do
    known = MapSet.new(Map.keys(baseline), &kind_of/1)

    actual
    |> Map.keys()
    |> Enum.group_by(&kind_of/1)
    |> Enum.filter(fn {kind, keys} ->
      kind != nil and not MapSet.member?(known, kind) and
        Enum.any?(keys, &(not MapSet.member?(mine, module_of(&1))))
    end)
    |> MapSet.new(&elem(&1, 0))
  end

  # A new resource shows in its other facts, and a contract states policies by `minimum`.
  defp declarable?(key),
    do: String.contains?(key, "/") and kind_of(key) != "policy"

  defp kind_of(key) do
    case key |> String.split("/") |> List.last() |> String.split(":", parts: 2) do
      [kind, _] -> kind
      ["state_machine"] -> "state_machine"
      _ -> nil
    end
  end

  defp claimant(key, foreign), do: Map.get(foreign, {:module, module_of(key)})

  defp module_of("resource:" <> rest), do: rest |> String.split("/") |> hd()
  defp module_of(_), do: nil

  defp item(key, reason), do: %{"criterion" => key, "reason" => reason}

  defp foreign_item(key, foreign) do
    key
    |> item("declared by another change's contract.yaml, so it is that change's work")
    |> Map.put("claimed_by", Enum.sort(Map.get(foreign, key) || claimant(key, foreign)))
  end

  defp vocabulary_item(key) do
    key
    |> item(
      "a kind of key this baseline predates, so the grader reads the whole " <>
        "vocabulary as drift, not this change's work"
    )
    |> Map.put("kind", kind_of(key))
  end
end
