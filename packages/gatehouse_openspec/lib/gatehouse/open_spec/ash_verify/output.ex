defmodule Gatehouse.OpenSpec.AshVerify.Output do
  @moduledoc """
  The grade of `mix gatehouse.openspec.ash_verify` as lines for a person or as JSON
  carrying `exit_code` (`verification/FR-1078`).
  """
  @moduledoc tier: :internal

  @doc "`{level, line}` pairs for a person, `:error` where the line explains a halt."
  @spec lines(map(), 0..3, keyword()) :: [{:info | :error, String.t()}]
  def lines(result, code, opts \\ []) do
    [
      {:info, "change: #{result["change"]}  ->  exit #{code} (#{label(code)})"},
      {:info, "satisfied: #{length(result["satisfied"])}"}
    ] ++
      Enum.flat_map(sections(), &section(&1, result)) ++
      baseline_age(result["baseline_age_days"]) ++
      suggested(result["remaining_work"], Keyword.get(opts, :emit_tasks, false))
  end

  @doc "The result with `exit_code`, as pretty JSON with sorted keys."
  @spec json(map(), 0..3) :: String.t()
  def json(result, code), do: pretty(Map.put(result, "exit_code", code))

  @doc "`term` as pretty JSON with sorted keys and `nil` as `null`."
  @spec pretty(term()) :: String.t()
  def pretty(term), do: term |> nulls() |> :json.format() |> IO.iodata_to_binary()

  defp nulls(nil), do: :null
  defp nulls(%{} = map), do: Map.new(map, fn {k, v} -> {k, nulls(v)} end)
  defp nulls(list) when is_list(list), do: Enum.map(list, &nulls/1)
  defp nulls(other), do: other

  defp sections do
    [
      {:error, "missing_capabilities", "cannot grade on this host, missing:", "?"},
      {:error, "unknown_capabilities",
       "cannot grade: `requires:` names capabilities no probe answers for " <>
         "(the defaults or `openspec: [ash_verify: [capabilities:]]`)", "?"},
      {:error, "ungraded_keys",
       "cannot grade: the contract uses keys this task does not grade, " <>
         "so the claims under them would be reported satisfied without being checked", "?"},
      {:error, "unknown_resources",
       "cannot grade: the contract names resources the DSL does not hold, " <>
         "and does not declare them `operation: added` or `operation: removed`", "?"},
      {:error, "unknown_coverage_keys",
       "cannot grade: `coverage_keys:` names keys the coverage registry does not hold", "?"},
      {:error, "states_nothing",
       "cannot grade: the contract states no claim and declares no scenario, " <>
         "so every criterion it has is met by doing nothing", nil},
      {:error, "ungradeable", "cannot grade:", "?"},
      {:info, "remaining_work", "remaining work:", "-"},
      {:info, "order_dependent",
       "order_dependent (failed beside the other scenarios, passed alone; " <>
         "a defect in the test's isolation, not in the code under test):", "~"},
      {:info, "unconfirmed",
       "unconfirmed (failed beside the other scenarios, not re-run alone " <>
         "past --isolate-limit; graded failed):", "?"},
      {:error, "scope_creep", "scope creep:", "!"},
      {:info, "scope_creep_foreign",
       "in the DSL since this baseline, but another change's work (not creep, not graded here):",
       "~"},
      {:info, "scope_creep_vocabulary",
       "in the DSL since this baseline, but a kind of key the baseline " <>
         "predates (grader vocabulary, not creep):", "?"},
      {:info, "scope_creep_known",
       "scope creep: UNKNOWN (no .baseline.json; run with --snapshot before iterating)", nil},
      {:info, "notes", "notes:", "-"}
    ]
  end

  defp section({level, "scope_creep_known", heading, nil}, result),
    do: if(result["scope_creep_known"], do: [], else: [{level, "\n" <> heading}])

  defp section({level, key, heading, nil}, result),
    do: if(result[key], do: [{level, "\n" <> heading}], else: [])

  defp section({level, key, heading, mark}, result) do
    case result[key] do
      items when is_list(items) and items != [] ->
        [{level, "\n" <> heading} | Enum.map(items, &{level, item(mark, &1)})]

      _ ->
        []
    end
  end

  defp item(mark, %{"claimed_by" => owners} = item),
    do: "  #{mark} #{item["criterion"]}  <- #{Enum.join(owners, ", ")}"

  defp item(mark, %{"criterion" => criterion, "reason" => reason}) when mark in ["?", "-", "!"],
    do: "  #{mark} #{criterion}\n      #{reason}"

  defp item(mark, %{"criterion" => criterion}), do: "  #{mark} #{criterion}"
  defp item(mark, text), do: "  #{mark} #{text}"

  defp baseline_age(days) when is_integer(days) and days >= 7 do
    [
      {:info,
       "\nbaseline: #{days} days old. `--snapshot` re-takes it; do that only when this " <>
         "change is starting, never to clear creep it has already caused."}
    ]
  end

  defp baseline_age(_days), do: []

  defp suggested([_ | _] = work, true) do
    [{:info, "\nsuggested tasks:"}] ++
      for {item, i} <- Enum.with_index(work, 1),
          do: {:info, "- [ ] #{i}. Satisfy `#{item["criterion"]}` (#{item["reason"]})"}
  end

  defp suggested(_work, _emit), do: []

  defp label(0), do: "satisfied"
  defp label(1), do: "remaining work"
  defp label(2), do: "scope creep"
  defp label(3), do: "cannot grade"
end
