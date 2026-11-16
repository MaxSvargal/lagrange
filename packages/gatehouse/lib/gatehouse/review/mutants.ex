defmodule Gatehouse.Review.Mutants do
  @moduledoc """
  The mutant source of `mix gatehouse.review` (`verification/FR-907`): the
  mutants of the clauses the diff touches (`Gatehouse.Mutation`), run file
  by file while the budget lasts. Each mutant no test killed is a finding,
  and each function of a file the budget did not reach is listed as
  unchecked. A file started runs to its end.

  `opts`: `budget:` milliseconds; `plan:`, `runner:` and `clock:` stand in
  for `Gatehouse.Mutation.plan/2`, `Gatehouse.Mutation.Runner.run/3` and the
  monotonic clock in milliseconds.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Review.Source

  alias Gatehouse.Mutation
  alias Gatehouse.Mutation.Mutant
  alias Gatehouse.Review.{Diff, Finding}

  @impl true
  def name, do: :mutant

  @impl true
  def run(%Diff{root: root, base: base}, opts) do
    budget = opts[:budget] || 600_000
    plan = opts[:plan] || (&Mutation.plan/2)
    runner = opts[:runner] || (&Mutation.Runner.run/3)
    clock = opts[:clock] || fn -> System.monotonic_time(:millisecond) end
    run_opts = Mutation.options(root, base: base)
    started = clock.()

    {ran, unchecked} =
      root
      |> plan.(base: base)
      |> Enum.group_by(& &1.file)
      |> Enum.sort()
      |> Enum.reduce({[], []}, fn {_file, mutants}, {ran, unchecked} ->
        if clock.() - started < budget,
          do: {ran ++ runner.(mutants, root, run_opts), unchecked},
          else: {ran, unchecked ++ mutants}
      end)

    {:ok,
     Enum.map(Mutation.survivors(ran), &survivor/1) ++
       Enum.map(not_run(ran) ++ functions(unchecked), &unchecked(&1, budget))}
  end

  defp not_run(mutants) do
    mutants
    |> Enum.filter(&(&1.outcome == :not_run))
    |> functions()
    |> Enum.map(&Map.put(&1, :why, "its tests did not pass before mutation"))
  end

  defp functions(mutants) do
    mutants
    |> Enum.group_by(&{&1.file, &1.module, &1.function})
    |> Enum.map(fn {_, [first | _] = all} ->
      %{mutant: first, line: Enum.min_by(all, & &1.line).line}
    end)
    |> Enum.sort_by(&{&1.mutant.file, &1.line})
  end

  defp survivor(%Mutant{} = m) do
    Finding.new!(
      source: :mutant,
      rule: "mutant.#{m.outcome}",
      file: m.file,
      line: m.line,
      claim: "#{m.operator} `#{m.from}` -> `#{m.to}` in #{Mutant.mfa(m)} #{outcome(m)}.",
      failure: "a bug of this shape in the changed clause ships with every test green.",
      fix: "add an assertion that fails when the code reads `#{m.to}`."
    )
  end

  defp outcome(%Mutant{outcome: :uncovered}), do: "survives: no test file loads it"
  defp outcome(%Mutant{tests: tests}), do: "survives all #{length(tests)} covering test file(s)"

  defp span(ms) when ms < 1000, do: "#{ms} ms"
  defp span(ms), do: "#{div(ms, 1000)} s"

  defp unchecked(%{mutant: m, line: line} = entry, budget) do
    Finding.new!(
      source: :mutant,
      rule: "mutant.unchecked",
      file: m.file,
      line: line,
      claim:
        "#{Mutant.mfa(m)} is unchecked: " <>
          Map.get(entry, :why, "the #{span(budget)} mutant budget ran out before it."),
      failure: "a test gap in this changed function would go unseen by this report.",
      fix: "mix gatehouse.mutate --function #{Mutant.mfa(m)}"
    )
  end
end
