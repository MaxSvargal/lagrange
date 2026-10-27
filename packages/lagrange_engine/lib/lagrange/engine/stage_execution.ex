defmodule Lagrange.Engine.StageExecution do
  @moduledoc """
  One stage's execution: the role invoked in a supervised task under the
  stage's two bounds (the silence deadline and the ceiling, read through
  `Lagrange.Engine.StageClock`), what a stage that died left, and the
  continuation policy that decides whether a stage that ran out of room goes
  again.

  ⚠️ **Names no job-queue module.** Queueing and retries belong to
  `Lagrange.Engine.Workers.StageWorker`; this is what a stage does once it runs.
  """

  alias Lagrange.Engine
  alias Lagrange.Engine.Directives
  alias Lagrange.Engine.RunWorkspace
  alias Lagrange.Engine.Executor
  alias Lagrange.Engine.Pause
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Reuse
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Runtime
  alias Lagrange.Engine.Runtime.Watcher
  alias Lagrange.Engine.StageClock
  alias Lagrange.Engine.StageSettlement
  alias Lagrange.Engine.StageTools
  alias Lagrange.Engine.Workspace

  @silence_continuations 2

  # ⚠️ `stage_started` is emitted when the stage row is **created** (the disposition
  # `ensure_stage/4` got from the database), not per attempt: a retry's second one
  # is a duplicate in the history that the port contract's join is tested against.
  @doc false
  def execute(%Context{} = context, disposition) do
    if disposition == :created do
      StageSettlement.emit(context, :stage_started, %{
        role: context.stage.role,
        attempt: context.stage.attempt
      })
    end

    if Pipelines.capability(context.run, context.stage.role, :workspace) == :writes,
      do: Lagrange.Engine.Restore.record_start(context.run)

    reuse_opts = [retry: context.resumed? or context.stage.attempt > 1]

    case Reuse.perform(context, reuse_opts, fn -> StageTools.holding(context, &invoke/1) end) do
      {:reused, stage} -> StageSettlement.settle_reused(Context.put_stage(context, stage))
      result -> result
    end
  end

  # One invocation of the stage, and the loop a continuation goes round.
  #
  # ⚠️ The recursion is the continuation: the SAME stage row, job and session go
  # again (`continue/1`). Re-entering via `enqueue/4` or the Coder<->Verifier loop
  # would charge a stage that is succeeding against the retry or attempt budget.
  defp invoke(%Context{} = context) do
    case advance_in_task(context) do
      {:ok, result} ->
        # ⚠️ Re-read: the driver wrote the plan and self-check to this row from inside
        # the agent, so a stale copy would send `self_check: nil` to a validation
        # whose job is to see `self_check: :failed`.
        with {:ok, context} <- StageSettlement.reload_stage(context) do
          # ⚠️ The summary map is the only channel from the process that made the
          # model call; `advance_in_task/1` puts the harness account on it. Never
          # written to the stage row (one copy, on the terminal event); absent if no role ran.
          harness = Map.get(result, :harness)

          case continuation_verdict(context, result, harness) do
            :continue -> continue(context)
            :exhausted -> exhausted(context, harness)
            :settle -> StageSettlement.settle_result(context, result, harness)
          end
        end

      {:error, reason} ->
        died(context, reason)
    end
  end

  # The stage's task died. Either a person paused the run,
  # which stopped the invocation on purpose, or it is a fault and travels on as
  # one. `Pause.paused?/2` answers `false` when it cannot read -- reading a
  # fault as a pause would swallow a real crash.
  #
  # The role's own process ending itself when a model call answered
  # `{:stopped, state}` (`Lagrange.Engine.Roles.Base.completion/4`,
  # `agents/FR-255`) is that same quiet stop.
  defp died(%Context{}, {:shutdown, {:run_not_executable, _id, _state} = reason}),
    do: {:cancel, reason}

  defp died(%Context{} = context, reason) do
    if Pause.paused?(context.run.id, scope: context.scope) do
      # `:cancel` rather than `:error`: the run is parked and will be moved by
      # the person who parked it or by the gate's expiry, so nothing is served
      # by the queue coming back for this job -- and coming back would burn the
      # attempts whose exhaustion `settle_ending/5` writes down as an ending.
      # A pause spends no continuation either.
      {:cancel, {:run_paused, context.run.id}}
    else
      {:error, reason}
    end
  end

  # Whether this ending is the harness running out of room rather than the role
  # finishing: `error_max_turns`, or a clean `success` whose contract read
  # failed while the workspace moved (a task list left unfinished). Never
  # `error_max_budget_usd`, though it is `{:capped, _}` too: the model role
  # parks that call at `:budget_reached` before it gets here
  # (`model-access/FR-029`, `agents/FR-425`).
  #
  # ⚠️ Only a `:error` result is a candidate: a readable output is done however
  # the harness ended, and `:refused` is the role's judgment, not lack of room.
  #
  # ⚠️ `:exhausted` is a third answer, not a `:settle`: a stage out of continuations
  # ends under `:continuations_exhausted`, not as its last invocation's failure.
  defp continuation_verdict(%Context{stage: stage} = context, %{status: :error}, harness)
       when is_map(harness) do
    if out_of_room?(context, harness) do
      case Pipeline.continuation_bound() do
        {:ok, bound} when stage.continuations < bound -> :continue
        # ⚠️ Unconfigured lands here, not on a default: a bound nobody chose is
        # not a bound, and the named ending is how an operator finds the missing
        # config line.
        _exhausted_or_unconfigured -> :exhausted
      end
    else
      :settle
    end
  end

  # A silent invocation is continued against its session at most
  # `@silence_continuations` times; the next silence settles as `:timeout`.
  defp continuation_verdict(
         %Context{stage: stage},
         %{status: :dispatch_expired, expired: :silence},
         _harness
       ) do
    case Pipeline.continuation_bound() do
      {:ok, bound} when stage.continuations < min(bound, @silence_continuations) -> :continue
      _spent_or_unconfigured -> :settle
    end
  end

  defp continuation_verdict(_context, _result, _harness), do: :settle

  defp out_of_room?(context, harness) do
    harness["subtype"] == "error_max_turns" or
      (harness["subtype"] == "success" and workspace_moved?(context))
  end

  # ⚠️ Read, never created: the platform's `ensure_workspace/1` is the
  # one door that makes a workspace, and a run with no environment has no
  # movement to report.
  #
  # Anything git cannot answer reads as "no movement": a failed measurement must
  # not extend a budget, or the loop is unbounded.
  defp workspace_moved?(%Context{run: run}) do
    with {:ok, root} when is_binary(root) <- RunWorkspace.workspace(run),
         {:ok, [_ | _]} <- Workspace.status(root) do
      true
    else
      _ -> false
    end
  end

  # Counts the continuation and goes round again.
  #
  # ⚠️ `continuations` goes up and the attempt does not (see `Lagrange.Engine.Stage`).
  # `Lagrange.Engine.Roles.Model` sees `continuations > 0` and launches with `--resume`
  # on the session id the harness announced on its `init` line.
  #
  # ⚠️ Also a delivery boundary: pending directives fold into the
  # resumed row in the count's transaction, so a rollback leaves them pending.
  #
  # A run paused or ended since the last invocation does not go round again:
  # the quiet cancel records nothing, because the pause or the cancel did.
  defp continue(%Context{} = context) do
    case Context.halted(context) do
      :live -> continue_live(context)
      {:halted, reason} -> {:cancel, reason}
    end
  end

  defp continue_live(%Context{} = context) do
    taken =
      Directives.deliver(context.run.id, [scope: context.scope], fn directives ->
        Engine.continue_stage(
          context.stage,
          %{input: Directives.fold(context.stage.input, directives)},
          scope: context.scope
        )
      end)

    with {:ok, stage} <- taken do
      context
      |> Context.put_stage(stage)
      |> invoke()
    end
  end

  # The stage was continued as far as it is allowed and still has not finished.
  #
  # The count is carried in the detail because a bound that is not stated is
  # not actionable -- the reader cannot tell a build that outgrew ten
  # continuations from a bound that was never configured, and those are
  # different things to do next.
  defp exhausted(%Context{stage: stage} = context, harness) do
    StageSettlement.finish(
      context,
      :continuations_exhausted,
      %{
        continuations: stage.continuations,
        # ⚠️ `nil` when the bound is unconfigured: that is what tells a stage that
        # spent its continuations from one never allowed any.
        continuation_bound: configured_continuation_bound(),
        role: stage.role
      },
      harness
    )
  end

  defp configured_continuation_bound do
    case Pipeline.continuation_bound() do
      {:ok, bound} -> bound
      {:error, :continuation_bound_unconfigured} -> nil
    end
  end

  # The stage runs in a supervised process of its own, not
  # in this job's.
  #
  # ⚠️ This process waits on another, so "the stage outran its bound" is a result
  # this job records and "the job crashed" is a retry; run inline, the two are
  # indistinguishable (`openspec/adr/0001-bound-the-stage-dispatch.md`).
  #
  # ⚠️ `async_nolink`: a crashing role reaches `Task.yield/2` as `{:exit, reason}`
  # and travels on as an error instead of taking the job down.
  defp advance_in_task(%Context{} = context) do
    %{silence_ms: silence_ms, ceiling_ms: ceiling_ms} =
      Executor.bounds(
        Pipelines.for_run(context.run),
        {context.stage.role, Map.get(context.stage, :pass)}
      )

    clock =
      StageClock.start(silence_ms, ceiling_ms, Lagrange.Engine.Clock.monotonic_time(:millisecond))

    # `Task.Supervisor.async_nolink/2` when tracing is off; when on, the
    # role's model calls stay inside this job's trace.
    # Under the uncapped `RoleSupervisor`: this process is the role, and the
    # stage's place under the cap is its waiter's (`Lagrange.Engine.StageRunner`).
    task =
      Lagrange.Tracing.async_nolink(Lagrange.Engine.RoleSupervisor, fn ->
        # ⚠️ `Executor.run/1` HERE, in the process that makes the calls: the
        # harness's account is process-local, and `run/1` takes it last so it
        # travels to the caller that may end the run.
        %{outcome: outcome, harness: harness} = Executor.run(context)
        Map.put(summarize(outcome), :harness, harness)
      end)

    await_stage(task, context, clock)
  end

  # ⚠️ Waits in slices: one `Task.yield(task, bound_ms)` only asks
  # "how long in total", so silence would be judged as wall time. Between slices it
  # reads the stamp the invocation writes via `Lagrange.Engine.Runtime.note_output/1`.
  #
  # ⚠️ No path leaves a process behind: an expiry interrupts the task and shuts
  # it down if it outlives the escalation, and on every other path it has
  # already answered. A run that parks holds no process.
  defp await_stage(task, %Context{} = context, clock) do
    case Task.yield(
           task,
           StageClock.slice_ms(clock, Lagrange.Engine.Clock.monotonic_time(:millisecond))
         ) do
      {:ok, %{status: _} = result} ->
        {:ok, result}

      {:ok, other} ->
        {:error, {:unexpected_stage_result, other}}

      # ⚠️ Returned as an error, NOT re-raised: it is `execute/2`'s and `advance/5`'s
      # return, so it reaches `settle_ending/5`, which lets the queue retry and
      # writes `:attempts_exhausted` on the last attempt (`quickstart.md` Scenario 1).
      #
      # ⚠️ `exit(reason)` leaves `perform/1` before `settle_ending/5`: a crash on the
      # LAST attempt would record no ending and strand the run `:running`.
      # `run_terminality_test.exs`'s *a spent worker exhausts* guards it.
      {:exit, reason} ->
        {:error, reason}

      nil ->
        judge_stage(task, context, clock)
    end
  end

  # ⚠️ A result, not an error: an expired bound happened to the stage and is no
  # fault in this job. Raising would retry the stage.
  defp judge_stage(task, %Context{} = context, clock) do
    now = Lagrange.Engine.Clock.monotonic_time(:millisecond)

    case StageClock.judge(clock, now, Runtime.last_output_at(context.run.id)) do
      {:run, clock} ->
        await_stage(task, context, clock)

      {:stop, expired, bound_ms} ->
        :ok = interrupt_stage(task)
        {:ok, %{status: :dispatch_expired, expired: expired, bound_ms: bound_ms}}
    end
  end

  # An expired bound interrupts the role's turn before it ends the role, so
  # the turn ends with a `result` the harness meters. The
  # mark makes the interrupted call answer `{:stopped, _}`, so the role
  # starts no further call; the escalation's graces bound the wait.
  defp interrupt_stage(task) do
    :ok = Watcher.interrupt(task.pid)

    case Task.yield(task, Lagrange.Engine.Harness.escalation_ms()) do
      nil -> _ = Task.shutdown(task, :brutal_kill)
      _answered -> :ok
    end

    :ok
  end

  # ⚠️ A **summary**, not the `Context`: it is the only channel from the process
  # that made the model call, and a context would carry a live `Lagrange.Scope`
  # across it. The caller re-reads the rest; its copy of the stage row is stale.
  defp summarize({:ok, _context, output}), do: %{status: :ok, output: output}

  # The stage was already closed before this attempt began. Its own status
  # rather than folded into `:ok`, because the caller must not re-close it --
  # see `execute/2` above, and `Roles.Base.execute_stage/1` for why a closed
  # stage is not re-executed at all.
  defp summarize({:finished, outcome, _output, _context}),
    do: %{status: :finished, outcome: outcome, detail: %{resumed_from: :closed_stage}}

  defp summarize({:refused, refusal, _context}), do: %{status: :refused, refusal: refusal}

  defp summarize({:escalated, trigger, _context}), do: %{status: :escalated, detail: trigger}

  defp summarize({:error, cause, detail, _context}),
    do: %{status: :error, cause: cause, detail: detail}
end
