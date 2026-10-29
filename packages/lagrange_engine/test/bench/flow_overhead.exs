# Per-step overhead of the engine (`agents/FR-469`): times runs of five-step
# fixtures and reports, per step, the median wall time, the database inserts
# and the Oban jobs. Each run counts its admission (thread, run row) too.
#
# Usage, from packages/lagrange_engine:
#     mix test test/bench/flow_overhead.exs
#     FLOW_OVERHEAD_RUNS=50 mix test test/bench/flow_overhead.exs

defmodule Lagrange.Engine.Bench.FlowOverhead do
  # Sync: node_global -- a timing run, measured without other tests' load
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.Generators

  @moduletag timeout: :infinity
  @steps 5

  defp runs, do: String.to_integer(System.get_env("FLOW_OVERHEAD_RUNS", "200"))

  @waiting 1_000

  defp cases do
    [
      {"tool pipeline, five stages", &tool_five/1},
      {"flow, five plain steps", &flow(Lagrange.Engine.Test.Flows.PlainFive, &1)},
      {"flow, five pure steps", &flow(Lagrange.Engine.Test.Flows.PureFive, &1)}
    ]
  end

  defp flow(module, scope), do: Test.run(module, %{}, scope: scope)

  defp tool_five(scope),
    do: Test.run(Lagrange.Engine.Test.ToolFivePipeline, "measure", scope: scope)

  defp count(table, key), do: :ets.update_counter(table, key, 1, {key, 0})

  defp attach(table) do
    id = "flow-overhead-#{System.unique_integer([:positive])}"

    :telemetry.attach_many(
      id,
      [[:lagrange, :platform, :test_repo, :query], [:oban, :job, :start]],
      fn
        [:lagrange, :platform, :test_repo, :query], _measure, %{query: "INSERT" <> _}, _config ->
          count(table, :inserts)

        [:oban, :job, :start], _measure, _meta, _config ->
          count(table, :jobs)

        _event, _measure, _meta, _config ->
          :ok
      end,
      nil
    )

    id
  end

  defp median(values) do
    sorted = Enum.sort(values)
    Enum.at(sorted, div(length(sorted), 2))
  end

  defp measure_waits(scope) do
    reports =
      for _ <- 1..@waiting, do: Test.run(Lagrange.Engine.Test.Flows.Waits, %{}, scope: scope)

    Enum.all?(reports, &(&1.run.state == :waiting)) || raise "a measured wait did not park"

    table = :ets.new(:flow_overhead, [:public, :set])
    id = attach(table)
    {micros, _report} = :timer.tc(fn -> Test.tick(hd(reports), 60_000) end)
    :telemetry.detach(id)
    counts = Map.new(:ets.tab2list(table))

    {micros / @waiting / 1000, Map.get(counts, :inserts, 0) / @waiting,
     Map.get(counts, :jobs, 0) / @waiting}
  end

  defp measure(run, scope) do
    table = :ets.new(:flow_overhead, [:public, :set])
    id = attach(table)

    samples =
      for _ <- 1..runs() do
        :ets.delete_all_objects(table)
        {micros, report} = :timer.tc(fn -> run.(scope) end)
        report.run.state == :completed || raise "a measured run ended #{report.run.state}"
        counts = Map.new(:ets.tab2list(table))
        {micros, Map.get(counts, :inserts, 0), Map.get(counts, :jobs, 0)}
      end

    :telemetry.detach(id)

    {
      median(Enum.map(samples, &elem(&1, 0))) / @steps / 1000,
      median(Enum.map(samples, &elem(&1, 1))) / @steps,
      median(Enum.map(samples, &elem(&1, 2))) / @steps
    }
  end

  setup do
    level = Logger.level()
    Logger.configure(level: :error)
    on_exit(fn -> Logger.configure(level: level) end)
  end

  test "per-step overhead" do
    {_tenant, scope} = Generators.Tenancy.tenant_with_scope()
    Test.bind_fakes()

    for {label, run} <- cases() do
      {ms, inserts, jobs} = measure(run, scope)

      IO.puts(
        "#{label}: #{runs()} runs, per step " <>
          "#{:erlang.float_to_binary(ms, decimals: 2)} ms, " <>
          "#{:erlang.float_to_binary(inserts, decimals: 1)} inserts, " <>
          "#{:erlang.float_to_binary(jobs, decimals: 1)} Oban jobs"
      )
    end

    {ms, inserts, jobs} = measure_waits(scope)

    IO.puts(
      "#{@waiting} waiting runs, one check each: per check " <>
        "#{:erlang.float_to_binary(ms, decimals: 2)} ms, " <>
        "#{:erlang.float_to_binary(inserts, decimals: 1)} inserts, " <>
        "#{:erlang.float_to_binary(jobs, decimals: 1)} Oban jobs"
    )
  end
end
