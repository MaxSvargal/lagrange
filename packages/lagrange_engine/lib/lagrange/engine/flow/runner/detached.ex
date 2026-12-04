defmodule Lagrange.Engine.Flow.Runner.Detached do
  @moduledoc """
  Child flow runs of `Lagrange.Engine.Flow.Runner` (`engine/FR-607`): a
  `flow` step's child, waited on or detached, and the join that settles a
  detached child's outcome at the step it `joins_at`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine
  alias Lagrange.Engine.Cancellation
  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Flow.Runner.Record
  alias Lagrange.Engine.Flow.Signals
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Stage

  @resources [Run, RunEvent, Stage]

  @doc false
  def start_child(ctx, step) do
    {:flow, flow} = step.executor
    [first | _] = Info.steps(flow)
    run = ctx.run

    Record.transact(fn ->
      child =
        Engine.admit_flow_run!(
          %{
            tenant_id: run.tenant_id,
            pipeline: Pipelines.name(flow),
            starting_stage: first.name,
            input: ctx.state["input"] || %{},
            scope_snapshot: run.scope_snapshot,
            parent_run_id: run.id,
            parent_policy: step.parent
          },
          scope: ctx.scope
        )

      Record.enqueue!(child.id, first.name)
      started(ctx, step, child)
    end)
  end

  defp started(ctx, %Step{detached: true} = step, child) do
    output = %{"child_run_id" => child.id}

    Record.record!(ctx, step, %{
      step_kind: :flow,
      input: output,
      output: output,
      started_at: Clock.now()
    })

    Runner.advance(Runner.put_state(ctx, step, output), Runner.successor(ctx, step))
  end

  defp started(ctx, step, child) do
    Record.record!(ctx, step, %{
      step_kind: :flow,
      input: %{"child_run_id" => child.id},
      outcome: nil,
      started_at: Clock.now(),
      finished_at: nil
    })

    Engine.wait_run!(ctx.run, %{current_stage: step.name}, scope: ctx.scope)
  end

  # The detached children that join at `step` (`engine/FR-607`): each one's
  # outcome replaces its step's result, a child still running cancelled first.
  @doc false
  def join_detached(ctx, :complete), do: ctx

  def join_detached(ctx, %Step{name: name}) do
    ctx.module
    |> Info.steps()
    |> Enum.filter(&(&1.detached and &1.joins_at == name))
    |> Enum.reduce(ctx, &join_child/2)
  end

  defp join_child(detached, ctx) do
    case ctx.state[to_string(detached.name)] do
      %{"child_run_id" => child_id} = started when not is_map_key(started, "state") ->
        outcome = join(ctx.run, child_id)
        stage = Record.stage(ctx.run.id, detached, nil, nil)
        Engine.settle_step!(stage, %{output: outcome}, scope: ctx.scope)
        Runner.put_state(ctx, detached, outcome)

      _joined_or_skipped ->
        ctx
    end
  end

  @doc false
  def start_detached(%Run{} = parent, flow, input, opts \\ []) do
    [first | _] = Info.steps(flow)

    Events.transact(@resources, fn ->
      with {:ok, child} <-
             Engine.admit_flow_run(
               %{
                 tenant_id: parent.tenant_id,
                 pipeline: Pipelines.name(flow),
                 starting_stage: first.name,
                 input: input,
                 scope_snapshot: parent.scope_snapshot,
                 parent_run_id: parent.id,
                 parent_policy: Keyword.get(opts, :parent, :cancel)
               },
               Keyword.take(opts, [:scope, :authorize?])
             ),
           {:ok, _job} <- Runner.enqueue(child.id, first.name) do
        {:ok, child}
      end
    end)
    |> case do
      {:ok, {:ok, child}} -> {:ok, child}
      {:ok, %Run{} = child} -> {:ok, child}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc false
  def join(%Run{id: parent_id}, child_id) do
    case Ash.get!(Run, child_id, authorize?: false) do
      %Run{parent_run_id: ^parent_id} = child -> joined(child)
      _other -> raise ArgumentError, "run #{child_id} is not a child of run #{parent_id}"
    end
  end

  defp joined(child) do
    child_id = child.id

    child =
      if child.state in [:completed, :failed, :cancelled, :expired],
        do: child,
        else: cancel_child(child)

    %{
      "child_run_id" => child_id,
      "state" => to_string(child.state),
      "result" => Signals.last_result(child_id)
    }
  end

  defp cancel_child(child) do
    case Cancellation.cancel(child, :cancelled_with_parent, authorize?: false) do
      {:ok, cancelled} -> cancelled
      {:error, _ended_meanwhile} -> Ash.get!(Run, child.id, authorize?: false)
    end
  end
end
