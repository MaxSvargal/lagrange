if !Code.ensure_loaded?(Ops.TestClosure), do: Code.require_file("test_closure.ex", __DIR__)

for part <- ~w(mutant scope operators runner report) do
  module = Module.concat(Ops.Mutation, Macro.camelize(part))

  if !Code.ensure_loaded?(module),
    do: Code.require_file("mutation/#{part}.ex", __DIR__)
end

defmodule Ops.Mutation do
  @moduledoc """
  On-demand mutation testing behind `mix mutate` (`verification/FR-020` to
  `verification/FR-028`). Never a gate: nothing but a person or an agent
  calls it.

  `opts`: `base:`, `module:`, `file:`, `function:` (each repeatable),
  `timeout:`, `baseline_timeout:`, `jobs:`, `env:` (extra `{name, value}`
  pairs for every suite a run starts), `report:` (`true` or a path) and
  `ports:`, passed to `Ops.TestClosure`.
  """

  alias Ops.Mutation.{Mutant, Operators, Report, Runner, Scope}

  @doc "The mutants of the scope `opts` names, without running anything."
  @spec plan(Path.t(), keyword()) :: [Mutant.t()]
  def plan(root, opts) do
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
    mutants = root |> plan(opts) |> Runner.run(root, opts)

    case Keyword.get(opts, :report) do
      nil -> :ok
      false -> :ok
      true -> Report.write(Path.join(root, "_build/mutation/report.json"), root, mutants, opts)
      path -> Report.write(Path.expand(path, root), root, mutants, opts)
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

for part <- ~w(record cli) do
  module = Module.concat(Ops.Mutation, Macro.camelize(part))

  if !Code.ensure_loaded?(module),
    do: Code.require_file("mutation/#{part}.ex", __DIR__)
end
