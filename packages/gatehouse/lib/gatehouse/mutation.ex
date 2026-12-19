defmodule Gatehouse.Mutation do
  @moduledoc """
  On-demand mutation testing behind `mix gatehouse.mutate` (`verification/FR-020` to
  `verification/FR-028`). Not a step of any gate: a person, an agent or a
  product's `loop: [finish:]` command runs it, as the coding loop's
  finish does for a `critical` change (`coding-loop/FR-020`).

  `opts`: `base:`, `module:`, `file:`, `function:` (each repeatable),
  `timeout:`, `baseline_timeout:`, `jobs:`, `env:` (extra `{name, value}`
  pairs for every suite a run starts), `report:` (`true` or a path) and
  `ports:`, passed to `Gatehouse.Tests.Closure`, and `runner:` (`fn mutants, root, opts -> mutants`),
  which stands in for the runs of the suites.

  The `mutation:` section of `.gatehouse.exs` supplies `sources:` (globs a
  diffed file must match; by default `lib/` and a kit's `test_kit/`, so a
  kit's own suite is mutated too, `verification/FR-1241`), `env:` (prepended to every run's) and
  `recorder:` (a `Gatehouse.Mutation.Recorder`). An app with no `deps`
  directory of its own runs its suite on the root's.
  """

  alias Gatehouse.Mutation.{Mutant, Operators, Report, Runner, Scope}

  @settings [sources: ["lib/**/*.ex", "test_kit/**/*.ex"], env: [], recorder: nil]

  @doc "The `sources:` a project with no `mutation: [sources:]` mutates."
  def default_sources, do: @settings[:sources]

  @doc "The `mutation:` section of the project at `root`, with its defaults."
  def settings(root \\ Gatehouse.Config.root()),
    do: :mutation |> Gatehouse.Config.section(root) |> Keyword.validate!(@settings)

  @doc "`opts` over the project's settings; `env:` pairs from both, the project's first."
  def options(root, opts) do
    settings = settings(root)

    settings
    |> Keyword.merge(opts)
    |> Keyword.put(:env, settings[:env] ++ Keyword.get(opts, :env, []))
  end

  @doc "The mutants of the scope `opts` names, without running anything."
  @spec plan(Path.t(), keyword()) :: [Mutant.t()]
  def plan(root, opts), do: planned(root, options(root, opts))

  defp planned(root, opts) do
    root
    |> Scope.select(opts)
    |> Enum.flat_map(fn {_file, clauses} ->
      clauses
      |> Enum.group_by(&{&1.module, &1.name, &1.arity})
      |> Enum.sort_by(fn {_, [first | _]} -> first.first end)
      |> Enum.flat_map(fn {_, function_clauses} -> function_mutants(function_clauses) end)
    end)
  end

  defp function_mutants(clauses) do
    clauses
    |> Enum.flat_map(fn clause -> Enum.map(Operators.variants(clause.node), &{clause, &1}) end)
    |> Enum.map_reduce(%{}, fn {clause, v}, seen ->
      n = Map.get(seen, v.operator, 0)

      mutant = %Mutant{
        id: "#{clause.file}:#{v.line}:#{v.operator}:#{n}",
        file: clause.file,
        line: v.line,
        module: clause.module,
        function: {clause.name, clause.arity},
        operator: v.operator,
        from: v.from,
        to: v.to,
        patch: {clause.meta, v.clause}
      }

      {mutant, Map.put(seen, v.operator, n + 1)}
    end)
    |> elem(0)
    |> Enum.reject(&(&1.from == &1.to))
  end

  @doc "Plans, selects tests, runs every mutant, and writes the report when asked."
  @spec run(Path.t(), keyword()) :: [Mutant.t()]
  def run(root, opts) do
    root = Path.expand(root)
    opts = options(root, opts)
    runner = Keyword.get(opts, :runner, &Runner.run/3)
    plan = planned(root, opts)
    required? = opts[:require_score] == true
    mutants = if plan == [], do: [], else: runner.(plan, root, opts)

    if (required? and plan != []) or (not required? and opts[:report] not in [nil, false]) do
      path = if is_binary(opts[:report]), do: opts[:report], else: "_build/mutation/report.json"
      Report.write(Path.expand(path, root), root, mutants, opts)
    end

    mutants
  end

  @doc "The mutants no test caught: `survived` and `uncovered`."
  def survivors(mutants), do: Enum.filter(mutants, &(&1.outcome in [:survived, :uncovered]))

  @doc "One line: place, operator, edit, function and outcome."
  def format(%Mutant{} = m) do
    "#{m.file}:#{m.line} #{m.operator} `#{m.from}` -> `#{m.to}` in #{Mutant.mfa(m)} (#{m.outcome || :planned})"
  end
end
