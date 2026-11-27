defmodule Lagrange.Engine.StageSettlement do
  @moduledoc """
  What a stage's outcome does to its run: settle and finish the stage, judge
  and record its checks, open the gates that follow, terminate the run or hand
  off to the next role, emitting as it goes.

  Called by `Lagrange.Engine.Workers.StageWorker` with the outcome
  `Lagrange.Engine.StageExecution` answered. A duplicate hand-off event is stopped
  only by the guard in `hand_off/4`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine
  alias Lagrange.Engine.Check.Context, as: CheckContext
  alias Lagrange.Engine.Checks
  alias Lagrange.Engine.Pause
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Runtime
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Workers.StageWorker

  require Ash.Query
  require Logger

  # Longer than the admission wait: a capacity refusal clears when any of the
  # tenant's runs ends, this one only when this run's in-flight invocation
  # finishes, so a shorter poll only re-confirms the same lock.
  #
  # ⚠️ Unbounded: `:global` releases the home lock when its holder dies, so this
  # never waits on something that cannot clear, and giving up would end a run
  # whose invocation is succeeding.
  @invocation_wait_seconds 15

  @doc false
  def settle_result(%Context{} = context, result, harness) do
    case result do
      %{status: :ok, output: output} ->
        finish(context, :ok, output, harness)

      # Closed on an earlier attempt; this one is here because the run's
      # bookkeeping failed. Closing it again would rewrite `finished_at` and emit a
      # second `stage_finished`.
      %{status: :finished, outcome: outcome, detail: detail} ->
        settle(context, outcome, detail, harness)

      %{status: :escalated, detail: trigger} ->
        finish(context, :escalated, trigger, harness)

      %{status: :refused, refusal: :self_check_failed} ->
        # Its own cause: "the agent decided not to" is not "the agent tried and
        # broke".
        finish(context, :self_check_failed, %{}, harness)

      # ⚠️ A snooze, and nothing is written or emitted: another invocation holds
      # this run's home, or the budget its call needs. On return the stage is usually closed, so
      # `Lagrange.Engine.Roles.Base.execute_stage/1` answers finished and this job settles only the run.
      %{status: :refused, refusal: :invocation_in_flight} ->
        {:snooze, @invocation_wait_seconds}

      %{status: :refused, refusal: refusal} ->
        # `:plan_missing` / `:self_check_missing`: the driver
        # was bypassed or the stage came early, not a judgment by the role. The
        # refusal travels in the detail so an operator can tell which.
        finish(context, :unexpected_fault, %{refusal: refusal}, harness)

      # ⚠️ `:timeout`, NOT `:execution_failed`: the role went quiet. The deadline is
      # in the detail so a hung stage is distinguishable from a misconfigured bound.
      %{status: :dispatch_expired, expired: :silence, bound_ms: bound_ms} ->
        finish(
          context,
          :timeout,
          %{expired: :silence, no_output_deadline_ms: bound_ms},
          harness
        )

      # ⚠️ A different cause: the stage was producing and the
      # allowance ran out; `:timeout` would report a talking model as silent. The
      # role rides along because ceilings are per role, naming the key to raise.
      %{status: :dispatch_expired, expired: :ceiling, bound_ms: bound_ms} ->
        finish(
          context,
          :stage_ceiling,
          %{
            expired: :ceiling,
            stage_ceiling_ms: bound_ms,
            role: context.stage.role
          },
          harness
        )

      %{status: :error, cause: cause, detail: detail} ->
        finish(context, cause, detail, harness)
    end
  end

  @doc false
  def reload_stage(%Context{} = context) do
    case Ash.get(Stage, context.stage.id, scope: context.scope) do
      {:ok, stage} -> {:ok, Context.put_stage(context, stage)}
      {:error, reason} -> {:error, reason}
    end
  end

  # ⚠️ `harness` arrives as an argument: it is produced in the stage's task process
  # (`advance_in_task/1`), not this one. Paths that end without running a role pass
  # `nil`, the honest record for an ending the platform decided.
  @doc false
  def finish(%Context{} = context, outcome, detail, harness) do
    {output, stage_detail} =
      case outcome do
        :ok -> {detail, %{}}
        _ -> {nil, detail}
      end

    case Engine.finish_stage(context.stage, outcome, %{output: output}, scope: context.scope) do
      {:ok, stage} ->
        context = Context.put_stage(context, Lagrange.Engine.StageProducts.view(stage))

        emit(context, :stage_finished, %{
          outcome: outcome,
          detail: stage_detail,
          spent_usd: spent_usd(context)
        })

        # `agents/FR-291`: the walls known once the stage is over. Never raises.
        :ok = Lagrange.Engine.Walls.AtStageFinish.record(stage)
        settle(context, outcome, stage_detail, harness)

      {:error, reason} ->
        # The stage could not be closed. Retrying is right: the work is done and
        # only the bookkeeping failed, and a run left mid-stage is ambiguous.
        {:error, reason}
    end
  end

  @doc "Settles a stage `Lagrange.Engine.Reuse` finished from stored artifacts."
  def settle_reused(%Context{stage: stage} = context) do
    context = Context.put_stage(context, Lagrange.Engine.StageProducts.view(stage))
    emit(context, :stage_finished, %{outcome: :ok, detail: %{}, spent_usd: spent_usd(context)})
    :ok = Lagrange.Engine.Walls.AtStageFinish.record(stage)
    settle(context, :ok, %{}, nil)
  end

  defp spent_usd(%Context{run: %{id: run_id}, scope: scope}) do
    Lagrange.Engine.Run
    |> Ash.Query.filter(id == ^run_id)
    |> Ash.Query.select([:spent_usd])
    |> Ash.read_one(scope: scope)
    |> case do
      {:ok, %{spent_usd: spent}} -> spent
      _other -> nil
    end
  end

  # A successful stage asks `Lagrange.Engine.Pipeline` what comes next; only the end
  # of the pipeline completes the run.
  #
  # ⚠️ Neither failing clause emits `:terminal`: `Lagrange.Engine.Changes.EmitTerminalEvent`
  # does, inside the transition, so *exactly one terminal event per run* holds on
  # every path that ends a run, Studio cancellation included.
  defp settle(%Context{} = context, :ok, _detail, harness) do
    for {module, function} <- Pipeline.effects(context.stage),
        do: apply(module, function, [context.run, context.stage])

    case judged(context) do
      :stopped ->
        :ok

      next ->
        if Pause.paused?(context.run.id, scope: context.scope),
          do: :ok,
          else: enact(context, next, harness)
    end
  end

  # An escalated coder hands its draft to the planner (`agents/FR-289`).
  defp settle(%Context{} = context, :escalated, _detail, _harness) do
    {:handoff, role, input, attempt} = Pipeline.escalate(context.run, context.stage)
    hand_off(context, role, input, attempt)
  end

  # A failing stage stops the run there: it never reaches
  # `Pipeline.after_stage/2`, so later stages cannot run.
  #
  # ⚠️ One exception, declared by the stage: a `salvage:` that finds something
  # the gate can still offer opens it, so the run parks rather than fails.
  defp settle(%Context{} = context, cause, detail, harness) do
    with {module, function} <- Pipeline.salvage(context.stage),
         true <- apply(module, function, [context.run, context.scope]),
         {:gate, kind, opts} <- Pipeline.after_stage(context.run, context.stage) do
      Logger.warning(
        "run #{context.run.id}: #{context.stage.role} failed with #{inspect(cause)}, " <>
          "and its #{kind} still has something to offer; opening it rather than failing the run"
      )

      gate(context, kind, opts, harness)
    else
      _nothing_to_salvage -> terminate_run(context, cause, detail, harness)
    end
  end

  @doc "Does what `Lagrange.Engine.Pipeline.follow/4` answered for the context's finished stage."
  @spec enact(Context.t(), Pipeline.next(), term()) :: :ok | {:error, term()}
  def enact(%Context{} = context, next, harness) do
    case next do
      :complete ->
        # ⚠️ Every other caller of `complete`/`fail` -- cancellation from
        # Studio, expiry -- passes nothing, which is how a platform-decided
        # ending records no harness account rather than a stale one.
        with {:ok, _run} <-
               Engine.complete_run(context.run, %{harness: harness}, scope: context.scope) do
          :ok
        end

      {:handoff, role, input, attempt} ->
        hand_off(context, role, input, attempt)

      {:gate, kind, opts} ->
        gate(context, kind, opts, harness)

      {:fail, cause, detail} ->
        terminate_run(context, cause, detail, harness)
    end
  end

  # The stage's `after` checks, judged once it finished `:ok` and before anything
  # follows it: effects, then judge, then record, then route. The verdicts are
  # written in one transaction, so a gate that opens next never precedes the
  # record of what opened it.
  #
  # ⚠️ A failed blocking check records nothing of its own beyond the verdict. It
  # is a repair, and the `:handoff` to the repairing stage is the row that says so.
  defp judged(%Context{run: %{id: run_id}} = context) do
    topic = Runtime.stop_topic(run_id)
    :ok = Phoenix.PubSub.subscribe(Lagrange.Engine.Config.pubsub(), topic)
    task = Lagrange.Tracing.async_nolink(Lagrange.Engine.RoleSupervisor, fn -> next(context) end)

    try do
      await_judged(task, run_id)
    after
      :ok = Phoenix.PubSub.unsubscribe(Lagrange.Engine.Config.pubsub(), topic)

      receive do
        {Runtime, :stop, ^run_id} -> :ok
      after
        0 -> :ok
      end
    end
  end

  defp await_judged(%Task{ref: ref} = task, run_id) do
    receive do
      {^ref, next} ->
        Process.demonitor(ref, [:flush])
        next

      {:DOWN, ^ref, :process, _pid, {exception, stacktrace}} when is_exception(exception) ->
        reraise exception, stacktrace

      {:DOWN, ^ref, :process, _pid, reason} ->
        exit(reason)

      {Runtime, :stop, ^run_id} ->
        _ = Task.shutdown(task, :brutal_kill)
        :stopped
    end
  end

  defp next(%Context{} = context) do
    module = Pipelines.for_run(context.run)
    step = {context.stage.role, Map.get(context.stage, :pass)}

    verdicts =
      Checks.judge(module, step, :after, %CheckContext{
        run: context.run,
        stage: context.stage,
        step: step,
        scope: context.scope,
        artifacts: Checks.artifacts(module, step, :after, context.run, context.stage.id)
      })

    record_verdicts(context, module, verdicts)

    routed =
      Checks.route(module, step, :after, verdicts, run: context.run, stage: context.stage)

    Pipeline.follow(context.run, context.stage, routed, Checks.failures(module, verdicts))
  end

  defp record_verdicts(_context, _module, []), do: :ok

  defp record_verdicts(%Context{} = context, module, verdicts) do
    Ash.transact(Lagrange.Engine.Run, fn ->
      for verdict <- verdicts,
          do: Checks.record(context.run, context.stage.id, module, verdict, context.scope)
    end)

    :ok
  end

  # ⚠️ Whether a gate is worth asking is the stage's declared guard's call, not the
  # worker's -- see the `:planner` row of `Lagrange.Engine.Pipeline.stages/0`.
  defp gate(%Context{} = context, kind, opts, harness) do
    case Pipeline.guard(context.stage) do
      nil ->
        open_gate(context, kind, opts)

      {module, function} ->
        case apply(module, function, [context.run, context.scope]) do
          :open -> open_gate(context, kind, opts)
          {:settle, mfa} -> open_and_settle(context, kind, opts, mfa)
          {:terminate, cause} -> terminate_run(context, cause, %{}, harness)
        end
    end
  end

  # Opens the gate `Pipeline.after_stage/2` named, which parks the run in the
  # same write (`Lagrange.Engine.Gates.open/3`). Resuming past it is
  # the gate's declared `answer`, reached from the canvas.
  defp open_gate(%Context{} = context, kind, opts) do
    with {:ok, _gate} <-
           Pipeline.open_gate(context.stage, kind, Keyword.put(opts, :scope, context.scope)) do
      :ok
    end
  end

  # Opened first, so the answer is the same recorded decision a
  # person's click would be. An answer that fails leaves the gate open and the
  # run parked on the question, which is the ordinary path rather than a stall.
  defp open_and_settle(%Context{} = context, kind, opts, {module, function, args}) do
    with :ok <- open_gate(context, kind, opts) do
      case apply(module, function, args) do
        {:ok, _settled} ->
          :ok

        {:error, reason} ->
          Logger.warning(
            "run #{context.run.id}: carried #{kind} gate left for a person: #{inspect(reason)}"
          )

          :ok
      end
    end
  end

  # ⚠️ The detail is logged HERE because this is the last place that holds it:
  # `finish/4` writes `output: nil` on any outcome but `:ok`, and the Studio
  # renders `:stage_finished` without reading `detail`.
  defp terminate_run(%Context{} = context, cause, detail, harness) do
    Logger.warning(
      "run #{context.run.id}: #{context.stage.role} failed with #{inspect(cause)}: " <>
        inspect(detail)
    )

    with {:ok, _run} <-
           Engine.fail_run(
             context.run,
             cause,
             %{
               failed_stage: context.stage.role,
               harness: harness,
               detail: failure_detail(detail)
             },
             scope: context.scope
           ) do
      # `:ok`, not `:error`: the run failed for a recorded reason, and the job did
      # what it was asked.
      :ok
    end
  end

  defp failure_detail(%{failures: failures}) when is_list(failures), do: %{failures: failures}
  defp failure_detail(_detail), do: nil

  # Order: guard -> run advances -> job enqueued -> handoff emitted.
  #
  # ⚠️ **A stage can reach this twice** (a retry after the run's bookkeeping failed).
  # `Oban` uniqueness stops a duplicate job but not a duplicate `handoff` event, so
  # the guard is the event itself.
  #
  # ⚠️ Enqueue before emit, so every crash point self-heals: no event means the retry
  # redoes both. The successor's `stage_started` may precede this; `seq` orders them.
  #
  # The successor's `input` goes onto its own row, via the job args `ensure_stage/4`
  # writes into `begin_stage`; nothing here writes to the predecessor.
  defp hand_off(%Context{} = context, role, input, attempt) do
    from = context.stage.role

    if handed_off?(context) do
      :ok
    else
      with {:ok, run} <- advance_with_job(context, role, input, attempt) do
        context = Context.put_run(context, run)
        emit(context, :handoff, %{from: from, to: role, attempt: attempt, input: input})
        :ok
      end
    end
  end

  # ⚠️ One transaction: an advanced run with no job would leave the successor's
  # stage with no row and nothing to start it.
  defp advance_with_job(%Context{} = context, role, input, attempt) do
    Ash.transact(Lagrange.Engine.Run, fn ->
      with {:ok, run} <- Engine.advance_run(context.run, role, %{}, scope: context.scope),
           {:ok, _job} <- StageWorker.enqueue(run, role, input, attempt: attempt) do
        run
      end
    end)
  end

  # Keyed on the predecessor's stage id, which the event carries: a stage hands
  # off once, and the history answers without a second column to keep in step.
  #
  # ⚠️ One indexed read of `(run_id, stage_id, kind)`, with
  # `not_found_error?: false` making *no such event* an answer. A failed read
  # answers `false`: the queue absorbs a second insert, a refusal would stall.
  @doc false
  def handed_off?(%Context{} = context) do
    case Engine.latest_event_for_stage_of_kind(
           context.run.id,
           context.stage.id,
           :handoff,
           scope: context.scope,
           not_found_error?: false
         ) do
      {:ok, nil} -> false
      {:ok, _event} -> true
      {:error, _reason} -> false
    end
  end

  @doc false
  def emit(%Context{} = context, kind, payload) do
    case Engine.emit_run_event(
           %{
             run_id: context.run.id,
             kind: kind,
             stage_id: context.stage.id,
             payload: payload
           },
           scope: context.scope
         ) do
      {:ok, _event} ->
        :ok

      {:error, reason} ->
        Logger.warning("agents: run #{context.run.id} could not emit #{kind}: #{inspect(reason)}")
    end

    context
  end
end
