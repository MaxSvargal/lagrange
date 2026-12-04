if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.ExampleSteps do
    @moduledoc """
    A `steps` example on a flow (`verification/FR-035`): `start`, `signal`,
    `tick` and `answer` driven through `Lagrange.Engine.Test`, a `signal` or
    `answer` that names a child step reaching that step's child run, then
    the run's final state checked against `outcome` and its roles against
    `expect roles:`.
    """
    use Boundary, top_level?: true
    @moduledoc tier: :internal

    alias Lagrange.Engine
    alias Lagrange.Engine.Flow.Info, as: FlowInfo
    alias Lagrange.Engine.Pipeline.Info, as: PipelineInfo
    alias Lagrange.Engine.Test
    alias Lagrange.Engine.Test.Report

    @doc false
    @spec run(module(), map(), map()) :: :ok
    def run(flow, example, built) do
      {last, report} =
        Enum.reduce(example.values.steps, {nil, nil}, fn {kind, _arg} = step, {_last, report} ->
          {kind, drive(flow, step, report, built)}
        end)

      assert_state!(example, last, report)
      assert_roles!(example, report)
      :ok
    end

    defp drive(flow, {:start, input}, nil, built),
      do: Test.run(flow, Map.new(input), scope: built.scope)

    defp drive(_flow, {kind, _arg}, nil, _built),
      do: raise(ArgumentError, "steps begin with start, not #{inspect(kind)}")

    defp drive(_flow, {:tick, ms}, report, _built), do: Test.tick(report, ms)

    defp drive(_flow, {:signal, {nil, name, payload}}, report, _built),
      do: Test.signal(report, name, Map.new(payload))

    defp drive(flow, {:signal, {child, name, payload}}, report, built) do
      flow |> target(child, report, built) |> Test.signal(name, Map.new(payload))
      Report.read(report.run.id, built.scope)
    end

    defp drive(_flow, {:signal, {name, payload}}, report, _built),
      do: Test.signal(report, name, Map.new(payload))

    defp drive(_flow, {:answer, {nil, action, inputs}}, report, _built),
      do: answer(report, action, inputs)

    defp drive(flow, {:answer, {child, action, inputs}}, report, built) do
      flow |> target(child, report, built) |> answer(action, inputs)
      Report.read(report.run.id, built.scope)
    end

    defp drive(_flow, {:answer, {action, inputs}}, report, _built),
      do: answer(report, action, inputs)

    defp drive(_flow, {:answer, action}, report, _built), do: Test.answer(report, action)

    defp drive(_flow, {kind, _arg}, _report, _built),
      do: raise(ArgumentError, "#{inspect(kind)} is not a step: start, signal, tick or answer")

    defp answer(report, action, inputs), do: Test.answer(report, action, Map.new(inputs))

    defp target(flow, child, report, built) do
      pipeline = flow |> child_flow(child) |> PipelineInfo.pipeline_name() |> to_string()

      children =
        report.run.id
        |> Engine.list_child_runs!(scope: built.scope)
        |> Enum.filter(&(to_string(&1.pipeline) == pipeline))

      case children do
        [run | _] ->
          Report.read(run.id, built.scope)

        [] ->
          raise ExUnit.AssertionError,
            message: "step #{inspect(child)} of #{inspect(flow)} has no child run to reach"
      end
    end

    defp child_flow(flow, child) do
      case FlowInfo.step(flow, child) do
        {:ok, %{kind: :flow, flow: module}} ->
          module

        _other ->
          raise ArgumentError, "#{inspect(child)} is not a child flow step of #{inspect(flow)}"
      end
    end

    defp assert_state!(%{outcome: outcome} = example, last, %Report{run: run}) do
      if run.state != outcome do
        raise ExUnit.AssertionError,
          message:
            "#{example.key}: expected outcome #{inspect(outcome)} after step #{inspect(last)}, " <>
              "the run is #{run.state}",
          left: outcome,
          right: run.state
      end
    end

    defp assert_roles!(example, report) do
      with {:ok, expect} <- Map.fetch(example.values, :expect),
           {:ok, roles} <- Keyword.fetch(List.wrap(expect), :roles),
           ran = Enum.map(report.stages, & &1.role),
           false <- ran == roles do
        raise ExUnit.AssertionError,
          message: "#{example.key}: the run's roles do not match expect roles:",
          left: roles,
          right: ran
      end

      :ok
    end
  end
end
