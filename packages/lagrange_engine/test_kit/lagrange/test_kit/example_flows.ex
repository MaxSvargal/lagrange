if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.ExampleFlows do
    @moduledoc """
    The flow engine behind the examples kit (`verification/FR-1233`): a flow
    step as a companion's subject, its `steps` driven through
    `Lagrange.Engine.Test`, its clock and its database sandbox
    (`verification/FR-035`).
    """
    @moduledoc tier: :internal

    @behaviour Lagrange.Examples.Flows

    alias Lagrange.Engine.Clock
    alias Lagrange.Engine.Flow.Checks
    alias Lagrange.Engine.Test.ExampleStep, as: Step
    alias Lagrange.Engine.Test.ExampleSteps, as: Steps
    alias Lagrange.Verification.Violated

    @impl true
    def flow?(module), do: Step.flow?(module)

    @impl true
    def run_step(flow, name, example, built) do
      {:ok, step} = Step.fetch(flow, name)
      state = Step.state(example.values)
      compensate? = example.outcome == :compensated

      try do
        context = Step.context(step, built, example.values[:waited] || 0)
        Step.run(flow, step, state, context, compensate?)
      rescue
        violated in Violated -> reraise %{violated | example: example.key}, __STACKTRACE__
      end
    end

    @impl true
    def run_steps(flow, example, built), do: Steps.run(flow, example, built)

    @impl true
    def pin(at), do: Clock.Fake.bind(at)

    @impl true
    def inputs(flow, name, generator) do
      case Step.fetch(flow, name) do
        {:ok, step} ->
          context = Step.context(step, %{})
          StreamData.filter(generator, &Checks.accepts?(step, %{"input" => &1}, context))

        :error ->
          generator
      end
    end

    @impl true
    def problems(flow, nil, examples) do
      for %{name: name} = example <- examples, !Map.get(example, :steps?) do
        "example #{inspect(name)} on flow #{inspect(flow)} has no steps"
      end
    end

    def problems(flow, name, examples) do
      case Step.fetch(flow, name) do
        {:ok, step} ->
          covered =
            for example <- examples,
                !Map.get(example, :steps?),
                into: MapSet.new(),
                do: example.outcome

          for {kind, path} <- Step.paths(step), path not in covered do
            case kind do
              :arm -> "arm #{inspect(path)} of #{step.kind} #{inspect(name)} has no example"
              :outcome -> "outcome #{inspect(path)} has no example"
            end
          end

        :error ->
          ["for: names #{inspect(name)}, which is not a step of #{inspect(flow)}"]
      end
    end

    @impl true
    def sandbox(tags), do: Lagrange.Engine.Test.Glue.impl().sandbox(tags)
  end
end
