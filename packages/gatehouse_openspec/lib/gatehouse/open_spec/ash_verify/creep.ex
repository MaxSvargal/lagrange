defmodule Gatehouse.OpenSpec.AshVerify.Creep do
  @moduledoc """
  Scope creep: what a change did that its contract does not declare
  (`verification/FR-1078`, `verification/FR-1220`). A fact another change's
  contract claims, or that sits under a module another change adds, is
  reported under `scope_creep_foreign`; a kind of key the whole baseline
  lacks, seen under a module this contract does not name, under
  `scope_creep_vocabulary`. Neither is creep.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.AshVerify.Claims

  @doc """
  The creep keys of the grade. With no baseline the delta of facts is
  unknown, and non-goals and escape hatches are graded alone. `opts`:
  `foreign_claims`, `implicit`, `changed_paths` and `escape_hatches`, as
  `Gatehouse.OpenSpec.AshVerify.grade/3` reads them.
  """
  @spec measure(map(), map(), map() | nil, keyword()) :: %{String.t() => term()}
  def measure(contract, actual, baseline, opts) do
    {creep, foreign, vocabulary} =
      if baseline, do: delta(contract, actual, baseline, opts), else: {[], [], []}

    declared = declared_hatches(contract)
    hatches = Keyword.get(opts, :escape_hatches, [])

    %{
      "scope_creep" =>
        creep ++
          non_goals(contract, opts[:changed_paths]) ++
          undeclared(hatches, declared, creep, contract),
      "scope_creep_foreign" => foreign,
      "scope_creep_vocabulary" => vocabulary,
      "scope_creep_known" => baseline != nil,
      "notes" => notes(contract, declared, hatches)
    }
  end

  @doc "Why the non-goal paths of `contract` cannot be graded: none when they can, or it states none."
  @spec unread_paths(map(), {:ok, [String.t()]} | {:error, String.t()} | nil) :: [map()]
  def unread_paths(contract, changed) do
    case {non_goal_paths(contract), changed} do
      {[], _} -> []
      {_, {:ok, _}} -> []
      {_, {:error, reason}} -> [item("non_goals", "the changed paths: #{reason}")]
      {_, nil} -> [item("non_goals", "the changed paths were not read")]
    end
  end

  @doc "The `non_goals[].paths` globs of `contract`."
  @spec non_goal_paths(map()) :: [String.t()]
  def non_goal_paths(contract) do
    for %{"paths" => paths} <- entries(contract, "non_goals"), glob <- List.wrap(paths), do: glob
  end

  @doc """
  What other changes' contracts claim, each with the claiming changes: a
  declared key as itself, an added module as `{:module, name}`, a declared
  removal as `{:removed, key}`.
  """
  @spec foreign_claims([{String.t(), map()}]) :: map()
  def foreign_claims(contracts) do
    for {owner, contract} <- contracts,
        key <-
          Enum.map(Claims.claims(contract), &foreign_key/1) ++
            Enum.map(Claims.removed_modules(contract), &{:removed, "resource:" <> &1}) ++
            Claims.added_modules(contract),
        reduce: %{} do
      acc -> Map.update(acc, key, [owner], &Enum.uniq([owner | &1]))
    end
  end

  defp foreign_key({id, %{present: false}}), do: {:removed, id}
  defp foreign_key({id, _expected}), do: id

  defp delta(contract, actual, baseline, opts) do
    foreign = Keyword.get(opts, :foreign_claims, %{})
    implicit = MapSet.new(Keyword.get(opts, :implicit, []))
    mine = Claims.modules(contract)

    {theirs, rest} =
      (added(contract, actual, baseline) ++
         modified(contract, actual, baseline) ++ removed(contract, actual, baseline))
      |> Enum.reject(&(implicit |> covering(&1["criterion"]) |> Enum.any?()))
      |> Enum.sort_by(& &1["criterion"])
      |> Enum.map(&Map.put(&1, "claimed_by", claimants(&1, foreign, mine)))
      |> Enum.split_with(&(&1["claimed_by"] != []))

    unlearned = unlearned_kinds(actual, baseline, mine)

    {vocabulary, creep} =
      rest
      |> Enum.map(&Map.delete(&1, "claimed_by"))
      |> Enum.split_with(&(&1["kind"] == "added" and kind_of(&1["criterion"]) in unlearned))

    {creep, Enum.map(theirs, &foreign_item/1), Enum.map(vocabulary, &vocabulary_item/1)}
  end

  defp added(contract, actual, baseline) do
    claimed = Claims.keys(contract)

    for {key, _fact} <- actual,
        declarable?(key) and not Map.has_key?(baseline, key) and key not in claimed,
        do: item(key, "added", "added to the DSL but not declared in contract.yaml")
  end

  defp modified(contract, actual, baseline) do
    claimed = Claims.keys(contract)

    for {key, was} <- baseline,
        kind_of(key) != "policy" and key not in claimed,
        now = actual[key],
        changes =
          for(
            {field, value} <- Enum.sort(was),
            Map.has_key?(now, field),
            now[field] != value,
            do: "#{field} #{inspect(value)} -> #{inspect(now[field])}"
          ),
        changes != [] do
      item(
        key,
        "modified",
        "changed in the DSL but not declared in contract.yaml: " <> Enum.join(changes, ", ")
      )
    end
  end

  defp removed(contract, actual, baseline) do
    declared =
      MapSet.new(
        for({id, %{present: false}} <- Claims.claims(contract), do: id) ++
          Enum.map(Claims.removed_modules(contract), &("resource:" <> &1))
      )

    for {key, _fact} <- baseline,
        declarable?(key) and not Map.has_key?(actual, key),
        Enum.empty?(covering(declared, key)),
        do: item(key, "removed", "removed from the DSL but not declared in contract.yaml")
  end

  # The ids among `ids` that are `key`, or a fact or resource it sits under.
  defp covering(ids, key), do: key |> ancestry() |> Enum.filter(&(&1 in ids))

  defp ancestry(key),
    do: key |> String.split("/") |> Enum.scan(&(&2 <> "/" <> &1))

  defp claimants(%{"criterion" => key, "kind" => kind}, foreign, mine) do
    claimed =
      if kind == "removed",
        do: key |> ancestry() |> Enum.flat_map(&Map.get(foreign, {:removed, &1}, [])),
        else: Map.get(foreign, key, [])

    module = module_of(key)
    adding = if module in mine, do: [], else: Map.get(foreign, {:module, module}, [])
    Enum.sort(if claimed == [], do: adding, else: Enum.uniq(claimed))
  end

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

  defp module_of("resource:" <> rest), do: rest |> String.split("/") |> hd()
  defp module_of(_), do: nil

  defp non_goals(contract, {:ok, paths}) do
    globs = non_goal_paths(contract)

    for path <- paths,
        matching = Enum.filter(globs, &Gatehouse.Glob.match?(&1, path)),
        matching != [] do
      item(path, "non_goal", "changed, though `non_goals` excludes #{Enum.join(matching, ", ")}")
    end
  end

  defp non_goals(_contract, _unread), do: []

  defp declared_hatches(contract) do
    for %{"at" => at} <- entries(contract, "escape_hatches"), id <- List.wrap(at), do: id
  end

  defp undeclared(hatches, declared, creep, contract) do
    touched =
      MapSet.union(Claims.modules(contract), MapSet.new(creep, &module_of(&1["criterion"])))

    for {at, kinds} <- hatches |> Enum.group_by(& &1.at, & &1.kind) |> Enum.sort(),
        at not in declared and module_of(at) in touched do
      item(
        at,
        "escape_hatch",
        "leaves the declarative DSL (#{kinds |> Enum.uniq() |> Enum.join(", ")}), and no `escape_hatches` entry has it as `at`"
      )
    end
  end

  defp notes(contract, declared, hatches) do
    found = MapSet.new(hatches, & &1.at)

    for(
      entry <- entries(contract, "non_goals"),
      values(entry, "paths") == [],
      do: "non_goals: #{label(entry)} has no `paths`, so nothing grades it"
    ) ++
      for(
        entry <- entries(contract, "escape_hatches"),
        values(entry, "at") == [],
        do: "escape_hatches: #{label(entry)} has no `at`, so it declares no hatch"
      ) ++
      for(at <- declared, at not in found, do: "escape_hatches: `at` #{at} names no escape hatch")
  end

  defp values(%{} = entry, key), do: List.wrap(entry[key])
  defp values(_prose, _key), do: []

  defp label(%{"what" => what}), do: inspect(what)
  defp label(entry), do: inspect(entry)

  defp entries(contract, key), do: contract |> Map.get(key) |> List.wrap()

  defp item(key, reason), do: %{"criterion" => key, "reason" => reason}
  defp item(key, kind, reason), do: key |> item(reason) |> Map.put("kind", kind)

  defp foreign_item(item),
    do: %{
      item
      | "reason" => "declared by another change's contract.yaml, so it is that change's work"
    }

  defp vocabulary_item(%{"criterion" => key}) do
    item(
      key,
      kind_of(key),
      "a kind of key this baseline predates, so the grader reads the whole vocabulary as drift, not this change's work"
    )
  end
end
