defmodule Lagrange.Engine.Flow.Runner.Jobs do
  @moduledoc """
  Provider jobs a flow step submitted (`agents/FR-480`): the job waits for
  its signal or the next poll, and ends by its result, its error or its
  deadline.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine
  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Flow.Runner.Record
  alias Lagrange.Engine.Flow.Runner.Waits
  alias Lagrange.Engine.Flow.Signals
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.RunEvent

  @doc false
  def submitted(ctx, step, open, job_ref, {started, deadline}) do
    due = Waits.earliest(DateTime.add(Clock.now(), step.every, :millisecond), deadline)

    Record.transact(fn ->
      open =
        open || Record.record!(ctx, step, %{outcome: nil, finished_at: nil, started_at: started})

      open = Engine.record_job!(open, job_ref, authorize?: false)

      Engine.settle_step!(open, %{wake_at: due, deadline_at: deadline, checks: 1},
        scope: ctx.scope
      )

      Engine.wait_run!(ctx.run, %{current_stage: step.name}, scope: ctx.scope)
      Record.enqueue!(ctx.run.id, step.name, attempt: ctx.attempt, at: due)
    end)
  end

  @doc false
  def check_job(ctx, step, stage) do
    now = Clock.now()
    context = Runner.context(ctx, step, stage.started_at || now)

    case job_result(ctx, step, stage, context) do
      {:done, output, cost} ->
        Record.transact(fn ->
          ctx = Waits.wake!(ctx)
          stage = Runner.close!(ctx, step, stage, output, cost)
          Runner.settled!(ctx, step, stage)
        end)

      {:error, reason} ->
        Runner.release!(ctx, stage)
        Runner.failed(ctx, step, {:error, reason})

      :pending ->
        if stage.deadline_at && DateTime.compare(now, stage.deadline_at) != :lt do
          cancel_job(step, stage, context)
          Runner.release!(ctx, stage)
          Runner.failed(ctx, step, {:error, :job_timeout})
        else
          due = Waits.earliest(DateTime.add(now, step.every, :millisecond), stage.deadline_at)

          Record.transact(fn ->
            Engine.settle_step!(stage, %{checks: stage.checks + 1, wake_at: due},
              scope: ctx.scope
            )

            Record.enqueue!(ctx.run.id, step.name, attempt: ctx.attempt, at: due)
          end)
        end
    end
  end

  defp job_result(ctx, step, stage, context) do
    case Signals.oldest(ctx.run.id, "job", [], %{"job_ref" => stage.job_ref}) do
      %RunEvent{payload: %{"payload" => payload}} ->
        {:done, payload["result"] || %{}, cost(payload["cost_usd"])}

      nil ->
        polled(step, stage, context)
    end
  end

  defp polled(%Step{executor: {:run, module}}, stage, context) do
    if Code.ensure_loaded?(module) and function_exported?(module, :status, 2) do
      case module.status(stage.job_ref, context) do
        {:done, output, cost} -> {:done, output, cost(cost)}
        {:error, reason} -> {:error, reason}
        _pending -> :pending
      end
    else
      :pending
    end
  end

  defp polled(_step, _stage, _context), do: :pending

  defp cancel_job(%Step{executor: {:run, module}}, stage, context) do
    if Code.ensure_loaded?(module) and function_exported?(module, :cancel, 2),
      do: module.cancel(stage.job_ref, context)

    :ok
  end

  defp cancel_job(_step, _stage, _context), do: :ok

  defp cost(nil), do: nil
  defp cost(%Decimal{} = cost), do: cost
  defp cost(cost) when is_integer(cost), do: Decimal.new(cost)
  defp cost(cost) when is_float(cost), do: Decimal.from_float(cost)
  defp cost(cost) when is_binary(cost), do: Decimal.new(cost)
end
