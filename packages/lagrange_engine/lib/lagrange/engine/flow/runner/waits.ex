defmodule Lagrange.Engine.Flow.Runner.Waits do
  @moduledoc """
  The waits of `Lagrange.Engine.Flow.Runner`: a `wait` step's or a waited
  child's condition checked until met, its deadline stored on its stage
  (`engine/FR-558`), and the next check scheduled.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Flow.Runner.Record
  alias Lagrange.Engine.Flow.Signals
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Stage
  alias Lagrange.Resource.Span

  @doc false
  def check(ctx, step, stage) do
    now = Clock.now()
    started = (stage && stage.started_at) || now
    context = Runner.context(ctx, step, started)

    case deadline(ctx, step, stage, context) do
      {:ok, deadline} -> watch(ctx, step, stage, {started, now, context}, deadline)
      {:error, reason} -> Runner.failed(ctx, step, {:error, reason})
    end
  end

  defp watch(ctx, step, stage, {started, now, context}, deadline) do
    case condition(ctx, step, stage, context) do
      {:met, output, input} ->
        waited(ctx, step, started, now)

        Record.transact(fn ->
          ctx = wake!(ctx)
          settle_wait!(ctx, step, stage, %{output: output, input: input, started_at: started})
          Runner.advance(Runner.put_state(ctx, step, output), Runner.successor(ctx, step))
        end)

      {:failed, reason} ->
        Runner.failed(ctx, step, {:error, reason})

      :unmet ->
        if deadline && DateTime.compare(now, deadline) != :lt do
          waited(ctx, step, started, now)

          Record.transact(fn ->
            ctx = wake!(ctx)

            settle_wait!(ctx, step, stage, %{
              output: %{"deadline_passed" => true},
              input: nil,
              started_at: started
            })

            Runner.advance(ctx, Runner.named(ctx, step.on_deadline))
          end)
        else
          pend(ctx, step, stage, started, deadline, now)
        end
    end
  end

  defp waited(ctx, step, started, now) do
    flow = Map.get(ctx.run, :pipeline)

    Span.emit(
      [:lagrange, :flow, flow, :step, step.name, :waited],
      %{wait: DateTime.diff(now, started, :millisecond)},
      Span.metadata(%{
        flow: flow,
        step: step.name,
        run_id: ctx.run.id,
        tenant_id: ctx.run.tenant_id
      })
    )
  end

  # The moment a wait or a job must end by: stored on its stage once it
  # began, so a function deadline is asked once (`engine/FR-558`).
  @doc false
  def deadline(_ctx, _step, %Stage{deadline_at: %DateTime{} = at}, _context), do: {:ok, at}

  def deadline(_ctx, %Step{deadline: ms}, _stage, context) when is_integer(ms),
    do: {:ok, DateTime.add(context.started_at, ms, :millisecond)}

  def deadline(ctx, %Step{deadline: {module, function}}, nil, context) do
    case apply(module, function, [ctx.state, context]) do
      %DateTime{} = at -> {:ok, at}
      _not_a_moment -> {:error, {:deadline_not_a_moment, {module, function}}}
    end
  end

  def deadline(_ctx, _step, _stage, _context), do: {:ok, nil}

  defp condition(ctx, %Step{kind: :wait, until: {module, function}}, _stage, context) do
    if apply(module, function, [ctx.state, context]), do: {:met, %{}, nil}, else: :unmet
  end

  defp condition(ctx, %Step{kind: :wait, on: {:signal, name}}, _stage, _context) do
    case Signals.oldest(ctx.run.id, to_string(name), taken(ctx.run.id)) do
      nil -> :unmet
      event -> {:met, event.payload["payload"] || %{}, %{"signal_seq" => event.seq}}
    end
  end

  defp condition(_ctx, %Step{kind: :wait, on: {:timer, ms}}, _stage, context) do
    if DateTime.diff(context.now, context.started_at, :millisecond) >= ms,
      do: {:met, %{}, nil},
      else: :unmet
  end

  defp condition(ctx, %Step{kind: :flow}, %Stage{input: %{"child_run_id" => child}}, _context) do
    case Signals.oldest(ctx.run.id, "child_finished", [], %{"child_run_id" => child}) do
      nil ->
        :unmet

      %RunEvent{payload: %{"payload" => %{"state" => "completed"} = ended}} ->
        {:met, ended["result"] || %{}, nil}

      %RunEvent{payload: %{"payload" => ended}} ->
        {:failed, "the child run #{child} ended #{ended["state"]}"}
    end
  end

  defp taken(run_id) do
    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and step_kind == :wait and
        not is_nil(fragment("(?->>'signal_seq')", input))
    )
    |> Ash.Query.select([:input])
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.input["signal_seq"])
  end

  defp pend(ctx, step, stage, started, deadline, now) do
    due = earliest(next_check(step, started, now), deadline)

    Record.transact(fn ->
      if stage do
        Engine.settle_step!(stage, %{checks: stage.checks + 1, wake_at: due}, scope: ctx.scope)
      else
        Record.record!(ctx, step, %{
          step_kind: :wait,
          checks: 1,
          wake_at: due,
          deadline_at: deadline,
          outcome: nil,
          started_at: started,
          finished_at: nil
        })

        Engine.wait_run!(ctx.run, %{current_stage: step.name}, scope: ctx.scope)
      end

      if due, do: Record.enqueue!(ctx.run.id, step.name, at: due)
    end)
  end

  defp next_check(%Step{on: {:signal, _name}}, _started, _now), do: nil

  defp next_check(%Step{on: {:timer, ms}}, started, _now),
    do: DateTime.add(started, ms, :millisecond)

  defp next_check(%Step{every: every}, _started, now), do: DateTime.add(now, every, :millisecond)

  @doc false
  def earliest(nil, other), do: other
  def earliest(one, nil), do: one
  def earliest(one, other), do: Enum.min([one, other], DateTime)

  defp settle_wait!(ctx, step, nil, attrs) do
    Record.record!(ctx, step, %{
      step_kind: :wait,
      checks: 1,
      output: attrs.output,
      input: attrs.input || %{},
      started_at: attrs.started_at
    })
  end

  defp settle_wait!(ctx, _step, stage, attrs) do
    Engine.settle_step!(
      stage,
      %{
        checks: stage.checks + 1,
        output: attrs.output,
        input: Map.merge(stage.input || %{}, attrs.input || %{}),
        outcome: :ok,
        finished_at: Clock.now(),
        wake_at: nil
      },
      scope: ctx.scope
    )
  end

  @doc false
  def wake!(%{run: %Run{state: :waiting} = run} = ctx) do
    :ok = Admission.occupy(run, scope: ctx.scope)
    %{ctx | run: Engine.wake_run!(run, %{}, scope: ctx.scope)}
  end

  def wake!(ctx), do: ctx
end
