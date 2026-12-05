if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.ExampleStep do
    @moduledoc """
    A flow step as an example's subject (`verification/FR-002`,
    `verification/FR-007`): its paths, the state and context it runs on, and
    one run of it with its `requires`, `ensures` and `invariant` checked.
    """
    use Boundary, top_level?: true
    @moduledoc tier: :internal

    alias Lagrange.Engine.Clock
    alias Lagrange.Engine.Flow.{Checks, Context, Info}
    alias Lagrange.Engine.Flow.Step, as: FlowStep

    @doc false
    @spec flow?(module()) :: boolean()
    def flow?(module) do
      Code.ensure_loaded?(module) and function_exported?(module, :spark_dsl_config, 0) and
        Lagrange.Engine.Flow.Dsl.Extension in Spark.extensions(module)
    end

    @doc "`generator` with only the draws step `name` of `flow` accepts."
    @spec inputs(module(), atom(), StreamData.t(term())) :: StreamData.t(term())
    def inputs(flow, name, generator) do
      case fetch(flow, name) do
        {:ok, step} ->
          context = context(step, %{})
          StreamData.filter(generator, &Checks.accepts?(step, %{"input" => &1}, context))

        :error ->
          generator
      end
    end

    @doc "Step `name` of `flow`."
    @spec fetch(module(), atom()) :: {:ok, FlowStep.t()} | :error
    def fetch(flow, name), do: Info.step(flow, name)

    @doc false
    @spec paths(FlowStep.t()) :: [{:arm | :outcome, term()}]
    def paths(%FlowStep{kind: :branch} = step),
      do: Enum.map(Keyword.keys(step.when || []) ++ [step.else], &{:arm, &1})

    def paths(%FlowStep{kind: :wait} = step) do
      lapse = if step.deadline, do: [step.on_deadline], else: []
      Enum.map([step.next || :complete] ++ lapse ++ [:waiting], &{:arm, &1})
    end

    def paths(%FlowStep{} = step) do
      compensated = if step.compensate, do: [:compensated], else: []
      Enum.map(List.wrap(step.outcomes) ++ compensated, &{:outcome, &1})
    end

    @doc false
    @spec state(map()) :: map()
    def state(values) do
      values
      |> Map.get(:state, %{})
      |> Map.new(fn {key, value} -> {to_string(key), value} end)
      |> Map.put("input", Map.new(values[:input] || %{}))
    end

    @doc """
    The context `step` runs in, under `built`'s scope, at the engine clock's
    now, its stage begun `waited` milliseconds before.
    """
    @spec context(FlowStep.t(), map(), non_neg_integer()) :: Context.t()
    def context(step, built, waited \\ 0) do
      now = Clock.now()
      started_at = DateTime.add(now, -waited, :millisecond)

      %Context{
        run_id: nil,
        step: step.name,
        scope: built[:scope],
        now: now,
        started_at: started_at
      }
    end

    @doc """
    Runs `step` of `flow` once: a branch answers the arm it takes; a wait
    answers the step it continues at, or `:waiting`; a step answers its body's
    result, or `:compensated` when `compensate?` and both its body and its
    `compensate/2` succeed.
    """
    @spec run(module(), FlowStep.t(), map(), Context.t(), boolean()) :: term()
    def run(_flow, %FlowStep{kind: :branch} = step, state, context, _compensate?) do
      Enum.find_value(step.when || [], step.else, fn {arm, {module, function}} ->
        if apply(module, function, [state, context]), do: arm
      end)
    end

    def run(_flow, %FlowStep{kind: :wait} = step, state, context, _compensate?) do
      cond do
        held?(step, state, context) -> step.next || :complete
        lapsed?(step, context) -> step.on_deadline
        true -> :waiting
      end
    end

    def run(flow, %FlowStep{kind: :step} = step, state, context, compensate?) do
      meta = %{tenant_id: tenant_id(context.scope), run_id: nil}
      :ok = Checks.requires(flow, step, state, context, meta)

      case execute(step.executor, state, context) do
        {:ok, output} ->
          :ok = Checks.ensures(flow, step, output, state, meta)
          state = Map.put(state, to_string(step.name), output)
          :ok = Checks.invariant(flow, step, state, context, meta)
          if compensate?, do: compensate(step, output, context), else: {:ok, output}

        other ->
          other
      end
    end

    def run(_flow, %FlowStep{kind: kind, name: name}, _state, _context, _compensate?) do
      raise ArgumentError, "step #{inspect(name)} is a #{kind}, which an example cannot run alone"
    end

    defp held?(%FlowStep{until: {module, function}}, state, context),
      do: apply(module, function, [state, context])

    defp held?(%FlowStep{on: {:timer, ms}}, _state, context),
      do: DateTime.diff(context.now, context.started_at, :millisecond) >= ms

    defp held?(%FlowStep{name: name, on: on}, _state, _context),
      do: raise(ArgumentError, "an example cannot run wait #{inspect(name)} on #{inspect(on)}")

    defp lapsed?(%FlowStep{deadline: nil}, _context), do: false

    defp lapsed?(%FlowStep{deadline: ms}, context),
      do: DateTime.diff(context.now, context.started_at, :millisecond) >= ms

    defp execute({:run, module}, state, context), do: module.run(state, context)

    defp execute({:action, resource, action}, _state, context) do
      resource
      |> Ash.ActionInput.for_action(action, %{}, scope: context.scope)
      |> Ash.run_action()
    end

    defp execute(executor, _state, _context),
      do: raise(ArgumentError, "an example cannot run a #{inspect(executor)} step")

    defp compensate(%FlowStep{compensate: nil}, output, _context), do: {:ok, output}

    defp compensate(%FlowStep{compensate: module}, output, context) do
      case module.compensate(output, context) do
        :ok -> :compensated
        {:ok, _result} -> :compensated
        other -> {:compensation_failed, other}
      end
    end

    defp tenant_id(%{tenant: %{id: id}}), do: id
    defp tenant_id(_scope), do: nil
  end
end
