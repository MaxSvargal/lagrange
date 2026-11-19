defmodule Lagrange.Engine.Flow.Runner do
  @moduledoc """
  Runs a flow's steps from its stage jobs (`agents/FR-461`–`FR-469`). A job
  names the step it starts at; the run's state is its input and the results
  of its finished steps. Consecutive pure steps share one job and are
  recorded together; any other step is recorded with the job that follows
  it in one transaction. A step that asks parks on its gate once it finishes
  (`agents/FR-476`); a stale step whose key is unchanged takes its stored
  result (`agents/FR-478`); a step with `variants:` runs once per seed and
  asks which to keep (`agents/FR-479`); a submitted provider job waits for
  its signal or the next poll (`agents/FR-480`). A `detached:` child runs
  beside its parent until the step it `joins_at` (`engine/FR-607`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.Budget
  alias Lagrange.Engine.Cancellation
  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Digest
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Flow.Checks
  alias Lagrange.Engine.Flow.Context
  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Flow.Signals
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Roles.Context, as: RoleContext
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Run.Changes.RecordActor
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts
  alias Lagrange.Engine.Steps
  alias Lagrange.Engine.Workers.StageWorker
  alias Lagrange.Resource.Span

  @resources [Run, RunEvent, Stage]
  @retry_ms 30_000
  @admission_wait_seconds 5

  @doc false
  @spec verify_queues!(keyword(), [module()]) :: :ok
  def verify_queues!(queues, flows \\ registered_flows()) do
    missing =
      for flow <- flows,
          %Step{queue: queue} = step <- Info.all_steps(flow),
          queue != nil and not Keyword.has_key?(queues, queue),
          do: "#{inspect(flow)} step #{inspect(step.name)} names queue #{inspect(queue)}"

    if missing == [] do
      :ok
    else
      raise ArgumentError,
            "no Oban queue runs these flow steps; add each queue to the product's " <>
              "Oban `queues:`:\n  " <> Enum.join(missing, "\n  ")
    end
  end

  defp registered_flows do
    if Code.ensure_loaded?(Lagrange.Engine.Config.pipelines()),
      do: Pipelines.declared(),
      else: []
  end

  @doc """
  Enqueues the job that runs `run_id` from `step`. Options: `:attempt`,
  `:item` (a map child's index), `:variant`, `:patch` (inputs an answer
  overrides), `:sweep` (pass finished steps on rather than stop at them),
  `:at`, when the engine's clock makes it due, and `:queue`, else the step's
  own `queue:` (`agents/FR-494`).
  """
  @spec enqueue(String.t(), atom() | String.t(), keyword()) ::
          {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(run_id, step, opts \\ []) do
    args =
      %{
        "run_id" => run_id,
        "flow" => true,
        "role" => to_string(step),
        "attempt" => Keyword.get(opts, :attempt, 1),
        "generation" => Ash.UUID.generate()
      }
      |> put_new("item", opts[:item])
      |> put_new("variant", opts[:variant])
      |> put_new("patch", if(opts[:patch] != %{}, do: opts[:patch]))
      |> put_new("sweep", if(opts[:sweep], do: true))

    case opts[:at] do
      nil ->
        args |> StageWorker.new(queue(run_id, step, opts)) |> Lagrange.Tracing.insert_job()

      %DateTime{} = at ->
        args
        |> Map.put("due_at", DateTime.to_iso8601(at))
        |> StageWorker.new([scheduled_at: at] ++ queue(run_id, step, opts))
        |> Lagrange.Tracing.insert_job()
    end
  end

  defp queue(run_id, step, opts) do
    case Keyword.fetch(opts, :queue) do
      {:ok, queue} -> [queue: queue]
      :error -> step_queue(run_id, step)
    end
  end

  defp step_queue(run_id, step) do
    with {:ok, %Run{} = run} <- Ash.get(Run, run_id, authorize?: false),
         {:ok, module} <- module(run),
         name when is_atom(name) and not is_nil(name) <- known_atom(to_string(step)),
         {_kind, %Step{queue: queue}} when is_atom(queue) and not is_nil(queue) <-
           Info.resolve(module, name) do
      [queue: queue]
    else
      _default -> []
    end
  end

  @doc """
  Admits a run of `flow` on `input` in the scope's tenant and enqueues its
  first step. The run acts for the scope's actor (`engine/FR-554`), or for
  no person with `actor: :platform`.
  """
  @spec start(module(), map(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def start(flow, input, opts) do
    scope = Keyword.fetch!(opts, :scope)
    [first | _] = Info.steps(flow)
    tenant_id = scope.tenant.id
    snapshot = %{"tenant_id" => tenant_id}

    snapshot =
      if opts[:actor] == :platform, do: Map.put(snapshot, "actor", "platform"), else: snapshot

    Events.transact(@resources, fn ->
      with {:ok, run} <-
             Engine.admit_flow_run(
               %{
                 tenant_id: tenant_id,
                 pipeline: Pipelines.name(flow),
                 starting_stage: first.name,
                 input: input,
                 scope_snapshot: snapshot,
                 subject: opts[:subject]
               },
               scope: scope
             ),
           {:ok, _job} <- enqueue(run.id, first.name) do
        {:ok, run}
      end
    end)
    |> case do
      {:ok, {:ok, run}} -> {:ok, run}
      {:ok, run} -> {:ok, run}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "The body of a flow's stage job."
  @spec perform(Oban.Job.t()) ::
          :ok | {:snooze, pos_integer()} | {:cancel, term()} | {:error, term()}
  def perform(%Oban.Job{args: args}) do
    with {:ok, run} <- fetch(args["run_id"]),
         :due <- due(args),
         {:ok, scope} <- RoleContext.step_scope(run),
         {:ok, module, step} <- resolve(run, args["role"], scope),
         {:ok, run} <- ensure_running(run, step.name, scope) do
      patch = args["patch"] || %{}

      ctx = %{
        run: run,
        scope: scope,
        module: module,
        attempt: args["attempt"] || 1,
        item: args["item"],
        variant: args["variant"],
        patch: patch,
        sweep: args["sweep"] == true,
        first: step,
        state: run |> state(module) |> patched(patch, args["variant"])
      }

      dispatch(ctx, step)
    end
  end

  defp fetch(run_id) when is_binary(run_id) do
    case Ash.get(Run, run_id, authorize?: false) do
      {:ok, %Run{state: state}} when state in [:completed, :failed, :cancelled, :expired] -> :ok
      {:ok, run} -> {:ok, run}
      {:error, _reason} -> {:cancel, {:run_not_found, run_id}}
    end
  end

  defp fetch(_run_id), do: {:cancel, :run_id_missing}

  defp due(%{"due_at" => due_at}) do
    {:ok, at, _offset} = DateTime.from_iso8601(due_at)

    case DateTime.diff(at, Clock.now(), :second) do
      early when early > 0 -> {:snooze, early}
      _due -> :due
    end
  end

  defp due(_args), do: :due

  defp module(run) do
    case Pipelines.fetch(run.pipeline) do
      {:ok, module} -> {:ok, module}
      :error -> {:cancel, {:unknown_flow, run.pipeline}}
    end
  end

  defp resolve(run, role, scope) do
    with {:ok, module} <- module(run),
         name when is_atom(name) and not is_nil(name) <- known_atom(role),
         {kind, step} when kind in [:step, :resume_at] <- Info.resolve(module, name) do
      {:ok, module, step}
    else
      _unresolved -> flow_changed(run, role, scope)
    end
  end

  defp flow_changed(run, role, scope) do
    flow = run.pipeline && Atom.to_string(run.pipeline)

    {:ok, _failed} =
      Engine.fail_run(
        run,
        :flow_changed,
        %{detail: %{"flow" => flow, "step" => role}},
        scope: scope
      )

    {:cancel, {:flow_changed, flow, role}}
  end

  defp known_atom(role) when is_binary(role) do
    String.to_existing_atom(role)
  rescue
    ArgumentError -> nil
  end

  defp known_atom(_role), do: nil

  defp ensure_running(%Run{state: :admitted} = run, step, scope) do
    case Admission.claim(run, scope: scope) do
      :ok ->
        case Engine.start_run(run, %{current_stage: step}, scope: scope) do
          {:ok, run} ->
            {:ok, run}

          {:error, reason} ->
            _ = Admission.release(run)
            {:error, reason}
        end

      {:error, refusal} when refusal in [:at_capacity, :not_my_turn] ->
        {:snooze, @admission_wait_seconds}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp ensure_running(%Run{state: state} = run, _step, _scope)
       when state in [:running, :waiting],
       do: {:ok, run}

  defp ensure_running(%Run{} = run, _step, _scope),
    do: {:cancel, {:run_not_executable, run.id, run.state}}

  defp patched(state, patch, nil) when patch == %{}, do: state

  defp patched(state, patch, variant) do
    input = Map.merge(state["input"] || %{}, patch)
    input = if is_integer(variant), do: Map.put(input, "seed", variant + 1), else: input
    Map.put(state, "input", input)
  end

  defp dispatch(ctx, step) do
    case stage(ctx.run.id, step, ctx.item, ctx.variant) do
      %Stage{finished_at: %DateTime{}, stale_at: nil, attempt: attempt} = stage
      when attempt >= ctx.attempt ->
        if ctx.sweep, do: proceed(ctx, step, stage), else: :ok

      %Stage{finished_at: %DateTime{}, stale_at: %DateTime{}, attempt: attempt} = stale
      when attempt >= ctx.attempt ->
        refresh(%{ctx | attempt: attempt + 1}, step, stale)

      %Stage{finished_at: nil, step_kind: :map} ->
        :ok

      %Stage{finished_at: nil, step_kind: kind} = stage when kind in [:wait, :flow] ->
        check(ctx, step, stage)

      %Stage{finished_at: nil, job_ref: ref, attempt: attempt} = stage
      when is_binary(ref) and attempt >= ctx.attempt ->
        check_job(%{ctx | attempt: attempt}, step, stage)

      _none ->
        fresh(ctx, step)
    end
  end

  defp fresh(ctx, step) do
    case Info.map_of(ctx.module, step.name) do
      %Step{} = map when is_integer(ctx.item) -> run_child(ctx, map, step)
      _not_a_child -> walk(ctx, step, [])
    end
  end

  defp proceed(ctx, step, stage) do
    case Info.map_of(ctx.module, step.name) do
      %Step{} = map when is_integer(ctx.item) ->
        transact(fn -> join(ctx, map, step, length(items(ctx.state, map))) end)

      _top ->
        transact(fn ->
          case standing(ctx, step, stage) do
            approved when approved in [:approved, :skipped] -> advance(ctx, successor(ctx, step))
            :asking -> :ok
            _unasked -> ask!(ctx, step, stage)
          end
        end)
    end
  end

  defp refresh(ctx, %Step{kind: :step, variants: nil} = step, stale) do
    key = key(ctx, step)

    if key == stale.key do
      [stale] = StageProducts.load([stale])

      transact(fn ->
        stage =
          record!(ctx, step, %{
            input: stale.input || %{},
            output: StageProducts.get(stale, :output),
            key: key,
            reused_from_stage_id: stale.id,
            started_at: Clock.now()
          })

        settled!(ctx, step, stage)
      end)
    else
      fresh(ctx, step)
    end
  end

  defp refresh(ctx, step, _stale), do: fresh(ctx, step)

  defp standing(_ctx, %Step{ask: nil}, _stage), do: :approved
  defp standing(ctx, _step, stage), do: Steps.standing(ctx.module, stage, gates_on([stage.id]))

  defp gates_on(stage_ids) do
    Gate
    |> Ash.Query.filter(stage_id in ^stage_ids)
    |> Ash.read!(authorize?: false)
  end

  defp settled!(ctx, %Step{ask: kind} = step, stage) when not is_nil(kind),
    do: ask!(ctx, step, stage)

  defp settled!(ctx, step, _stage), do: advance(ctx, successor(ctx, step))

  defp ask!(_ctx, step, stage) do
    {:ok, _gate} = Gates.open(stage, step.ask, authorize?: false)
    :ok
  end

  defp walk(ctx, step, buffer), do: ctx |> join_detached(step) |> stride(step, buffer)

  defp stride(ctx, :complete, buffer) do
    transact(fn ->
      flush(ctx, buffer)
      complete!(ctx)
    end)
  end

  defp stride(ctx, %Step{kind: :branch} = step, buffer),
    do: walk(ctx, named(ctx, arm(ctx, step)), buffer)

  defp stride(%{sweep: true} = ctx, %Step{} = step, [_ | _] = buffer) do
    transact(fn ->
      flush(ctx, buffer)
      enqueue!(ctx.run.id, step.name, sweep: true)
    end)
  end

  defp stride(ctx, %Step{kind: :step, pure: true, ask: nil, variants: nil} = step, buffer) do
    started = Clock.now()

    case body(ctx, step, started) do
      {:ok, output} ->
        walk(put_state(ctx, step, output), successor(ctx, step), [
          {step, output, started} | buffer
        ])

      failure ->
        failed(ctx, step, failure)
    end
  end

  defp stride(ctx, step, [_ | _] = buffer) do
    transact(fn ->
      flush(ctx, buffer)
      enqueue!(ctx.run.id, step.name)
    end)
  end

  defp stride(ctx, %Step{kind: :step, variants: count} = step, [])
       when is_integer(count) and is_nil(ctx.variant) do
    transact(fn ->
      for variant <- 0..(count - 1) do
        enqueue!(ctx.run.id, step.name,
          attempt: ctx.attempt,
          variant: variant,
          patch: ctx.patch,
          sweep: ctx.sweep
        )
      end
    end)
  end

  defp stride(ctx, %Step{kind: :step} = step, []) do
    started = Clock.now()

    case deadline(ctx, step, nil, context(ctx, step, started)) do
      {:ok, deadline} -> run_step(ctx, step, started, deadline)
      {:error, reason} -> failed(ctx, step, {:error, reason})
    end
  end

  defp stride(ctx, %Step{kind: :map} = step, []), do: start_map(ctx, step)
  defp stride(ctx, %Step{kind: :wait} = step, []), do: check(ctx, step, nil)
  defp stride(ctx, %Step{kind: :flow} = step, []), do: start_child(ctx, step)

  defp run_step(ctx, step, started, deadline) do
    case reserve(ctx, step, started) do
      {:ok, open} ->
        case body(ctx, step, started) do
          {:ok, output} ->
            transact(fn ->
              stage = close!(ctx, step, open, output, nil)
              finish!(ctx, step, stage)
            end)

          {:submitted, job_ref} when is_binary(job_ref) ->
            submitted(ctx, step, open, job_ref, {started, deadline})

          failure ->
            release!(ctx, open)
            failed(ctx, step, failure)
        end

      :parked ->
        :ok
    end
  end

  defp advance(ctx, :complete), do: complete!(ctx)
  defp advance(ctx, %Step{} = step), do: enqueue!(ctx.run.id, step.name, sweep: ctx.sweep)

  defp finish!(%{variant: variant} = ctx, step, stage) when is_integer(variant) do
    run_id = ctx.run.id
    attempt = ctx.attempt

    Run
    |> Ash.Query.filter(id == ^run_id)
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read_one!(authorize?: false)

    done =
      Stage
      |> Ash.Query.filter(
        run_id == ^run_id and role == ^step.name and attempt == ^attempt and
          not is_nil(variant) and not is_nil(finished_at)
      )
      |> Ash.count!(authorize?: false)

    if done == step.variants, do: ask!(ctx, step, stage), else: :ok
  end

  defp finish!(ctx, step, stage), do: settled!(ctx, step, stage)

  defp reserve(ctx, %Step{executor: {:run, module}} = step, started) do
    if Code.ensure_loaded?(module) and function_exported?(module, :estimate, 2) do
      amount = module.estimate(ctx.state, context(ctx, step, started))
      open = open_stage(ctx, step, started)

      case Budget.reserve(ctx.run, open, amount) do
        {:ok, _run} ->
          {:ok, %{open | reserved_usd: Decimal.add(open.reserved_usd, amount)}}

        {:parked, limit} ->
          Budget.park(
            %RoleContext{run: ctx.run, stage: open, scope: ctx.scope, role_module: step.name},
            limit
          )

        {:error, reason} ->
          raise "run #{ctx.run.id}: #{step.name} could not reserve: #{inspect(reason)}"
      end
    else
      {:ok, nil}
    end
  end

  defp reserve(_ctx, _step, _started), do: {:ok, nil}

  defp open_stage(ctx, step, started) do
    case stage(ctx.run.id, step, ctx.item, ctx.variant) do
      %Stage{finished_at: nil, step_kind: :step, attempt: attempt} = open
      when attempt == ctx.attempt ->
        open

      _none ->
        record!(ctx, step, %{outcome: nil, finished_at: nil, started_at: started})
    end
  end

  defp close!(ctx, step, nil, output, _cost),
    do: record!(ctx, step, %{output: output, started_at: Clock.now()})

  defp close!(ctx, _step, %Stage{} = open, output, cost) do
    stage =
      Engine.settle_step!(
        open,
        %{output: output, outcome: :ok, finished_at: Clock.now(), wake_at: nil},
        scope: ctx.scope
      )

    settle_cost!(ctx, open, cost)
    stage
  end

  defp settle_cost!(ctx, %Stage{reserved_usd: reserved} = stage, cost) do
    if Decimal.gt?(reserved, 0) or cost do
      {:ok, _run} = Budget.settle(ctx.run, stage, reserved, cost || reserved)
    end

    :ok
  end

  defp release!(_ctx, nil), do: :ok

  defp release!(ctx, %Stage{reserved_usd: reserved} = stage) do
    if Decimal.gt?(reserved, 0),
      do: {:ok, _run} = Budget.settle(ctx.run, stage, reserved, Decimal.new(0))

    :ok
  end

  defp submitted(ctx, step, open, job_ref, {started, deadline}) do
    due = earliest(DateTime.add(Clock.now(), step.every, :millisecond), deadline)

    transact(fn ->
      open = open || record!(ctx, step, %{outcome: nil, finished_at: nil, started_at: started})
      open = Engine.record_job!(open, job_ref, authorize?: false)

      Engine.settle_step!(open, %{wake_at: due, deadline_at: deadline, checks: 1},
        scope: ctx.scope
      )

      Engine.wait_run!(ctx.run, %{current_stage: step.name}, scope: ctx.scope)
      enqueue!(ctx.run.id, step.name, attempt: ctx.attempt, at: due)
    end)
  end

  defp check_job(ctx, step, stage) do
    now = Clock.now()
    context = context(ctx, step, stage.started_at || now)

    case job_result(ctx, step, stage, context) do
      {:done, output, cost} ->
        transact(fn ->
          ctx = wake!(ctx)
          stage = close!(ctx, step, stage, output, cost)
          settled!(ctx, step, stage)
        end)

      {:error, reason} ->
        release!(ctx, stage)
        failed(ctx, step, {:error, reason})

      :pending ->
        if stage.deadline_at && DateTime.compare(now, stage.deadline_at) != :lt do
          cancel_job(step, stage, context)
          release!(ctx, stage)
          failed(ctx, step, {:error, :job_timeout})
        else
          due = earliest(DateTime.add(now, step.every, :millisecond), stage.deadline_at)

          transact(fn ->
            Engine.settle_step!(stage, %{checks: stage.checks + 1, wake_at: due},
              scope: ctx.scope
            )

            enqueue!(ctx.run.id, step.name, attempt: ctx.attempt, at: due)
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

  defp successor(_ctx, %Step{next: next}) when next in [nil, :complete], do: :complete
  defp successor(ctx, %Step{next: next}), do: named(ctx, next)

  defp named(_ctx, :complete), do: :complete

  defp named(ctx, name) do
    {:ok, step} = Info.step(ctx.module, name)
    step
  end

  defp arm(ctx, step) do
    context = context(ctx, step, Clock.now())

    Enum.find_value(step.when || [], step.else, fn {name, {module, function}} ->
      if apply(module, function, [ctx.state, context]), do: name
    end)
  end

  defp put_state(ctx, step, output),
    do: %{ctx | state: Map.put(ctx.state, to_string(step.name), output)}

  defp body(ctx, step, started) do
    context = context(ctx, step, started)
    meta = %{tenant_id: ctx.run.tenant_id, run_id: ctx.run.id}
    :ok = Checks.requires(ctx.module, step, ctx.state, context, meta)

    case attempt(ctx, step, context) do
      {:ok, output} = ok ->
        :ok = Checks.ensures(ctx.module, step, output, ctx.state, meta)
        state = Map.put(ctx.state, to_string(step.name), output)
        :ok = Checks.invariant(ctx.module, step, state, context, meta)
        ok

      failure ->
        failure
    end
  end

  defp attempt(ctx, step, context) do
    flow = Map.get(ctx.run, :pipeline)

    Span.span(
      [:lagrange, :flow, flow, :step, step.name],
      %{
        flow: flow,
        step: step.name,
        run_id: ctx.run.id,
        tenant_id: ctx.run.tenant_id,
        attempt: ctx.attempt
      },
      fn -> step.executor |> execute(ctx, step, context) |> result() end
    )
  rescue
    error -> {:retry, Exception.message(error)}
  end

  defp execute({:run, module}, ctx, _step, context), do: module.run(ctx.state, context)

  defp execute({:action, resource, action}, ctx, step, _context) do
    resource
    |> Ash.ActionInput.for_action(action, arguments(ctx, step, resource, action),
      scope: ctx.scope
    )
    |> Ash.run_action()
  end

  defp execute(_executor, _ctx, _step, _context), do: {:error, :unsupported_executor}

  # The arguments the action declares, from the run's input overlaid by the
  # outputs of the steps it reads, a later read winning (`engine/FR-555`).
  defp arguments(ctx, step, resource, action) do
    declared =
      resource
      |> Ash.Resource.Info.action(action)
      |> Map.get(:arguments, [])
      |> Enum.map(&to_string(&1.name))

    [ctx.state["input"] | Enum.map(step.inputs || [], &ctx.state[to_string(&1)])]
    |> Enum.filter(&is_map/1)
    |> Enum.reduce(%{}, &Map.merge(&2, Map.take(stringify(&1), declared)))
  end

  defp stringify(map), do: Map.new(map, fn {key, value} -> {to_string(key), value} end)

  defp result({:ok, %{} = output}), do: {:ok, output}
  defp result({:submitted, job_ref}) when is_binary(job_ref), do: {:submitted, job_ref}
  defp result({:retry, reason}), do: {:retry, reason}
  defp result({:error, reason}), do: {:error, reason}
  defp result(other), do: {:error, {:unexpected_result, other}}

  defp context(ctx, step, started) do
    %Context{
      run_id: ctx.run.id,
      step: step.name,
      attempt: ctx.attempt,
      item: ctx.item,
      scope: ctx.scope,
      now: Clock.now(),
      started_at: started,
      settings: Lagrange.Engine.Flow.Settings.load(ctx.module, ctx.run.settings)
    }
  end

  defp failed(ctx, step, {:retry, _reason}) when ctx.attempt < step.attempts do
    {:ok, _job} =
      enqueue(ctx.run.id, ctx.first.name,
        attempt: ctx.attempt + 1,
        item: ctx.item,
        at: Clock.in_ms(@retry_ms)
      )

    :ok
  end

  defp failed(ctx, step, {_kind, reason}) do
    ctx.run
    |> compensable()
    |> Enum.each(fn {done, stage} -> compensate(ctx, done, stage, 1) end)

    {:ok, run} = Ash.get(Run, ctx.run.id, authorize?: false)

    if run.state in [:admitted, :running, :waiting] do
      {:ok, _failed} =
        Engine.fail_run(
          run,
          :execution_failed,
          %{failed_stage: step.name, detail: %{"reason" => describe(reason)}},
          scope: ctx.scope
        )
    end

    :ok
  end

  defp finished(run_id) do
    Stage
    |> Ash.Query.filter(run_id == ^run_id and not is_nil(finished_at) and is_nil(item))
    |> Ash.Query.sort(inserted_at: :desc, id: :desc)
    |> Ash.read!(authorize?: false)
  end

  @doc false
  # The finished steps of `run` that declare a compensation, newest first, each
  # with its stage: what a failed run undoes, in the order it undoes them. `[]`
  # for a run that is no flow's, or whose flow is not registered.
  @spec compensable(Run.t()) :: [{Step.t(), Stage.t()}]
  def compensable(%Run{origin: :flow} = run) do
    case module(run) do
      {:ok, module} ->
        for stage <- finished(run.id),
            {:step, %Step{compensate: undo} = step} <- [Info.resolve(module, stage.role)],
            not is_nil(undo),
            do: {step, stage}

      _unknown_flow ->
        []
    end
  end

  def compensable(%Run{}), do: []

  @doc false
  # Runs `stage`'s compensation as `scope`, with the step's attempts, and records
  # its result as a `:step_compensated` or `:compensation_failed` run event
  # (`engine/FR-571`).
  @spec compensate_as(Run.t(), Lagrange.Scope.t(), Step.t(), Stage.t()) :: :ok
  def compensate_as(%Run{} = run, scope, %Step{} = step, %Stage{} = stage) do
    # `step` came from `compensable/1`, so the run's flow is registered.
    {:ok, module} = module(run)

    compensate(
      %{run: run, module: module, scope: scope, attempt: 1, item: nil, after_end: true},
      step,
      stage,
      1
    )
  end

  defp compensate(ctx, step, stage, attempt) do
    context = context(%{ctx | attempt: attempt}, step, stage.started_at)

    outcome =
      try do
        step.compensate.compensate(StageProducts.get(stage, :output), context)
      rescue
        error -> {:retry, Exception.message(error)}
      end

    case outcome do
      ok when ok == :ok or elem(ok, 0) == :ok ->
        emit_event(ctx, :step_compensated, %{"step" => to_string(step.name)})

      _failure when attempt < step.attempts ->
        compensate(ctx, step, stage, attempt + 1)

      {_kind, reason} ->
        emit_event(ctx, :compensation_failed, %{
          "step" => to_string(step.name),
          "reason" => describe(reason)
        })

      other ->
        emit_event(ctx, :compensation_failed, %{
          "step" => to_string(step.name),
          "reason" => describe(other)
        })
    end
  end

  defp emit_event(ctx, kind, payload) do
    Engine.emit_run_event!(%{run_id: ctx.run.id, kind: kind, payload: payload},
      authorize?: false,
      context: %{compensation_after_end: Map.get(ctx, :after_end, false)}
    )

    :ok
  end

  defp describe(reason) when is_binary(reason), do: reason
  defp describe(reason), do: inspect(reason)

  defp start_map(ctx, step) do
    items = items(ctx.state, step)
    started = Clock.now()

    case length(items) do
      0 ->
        transact(fn ->
          record!(ctx, step, %{
            step_kind: :map,
            input: %{"count" => 0},
            output: %{"results" => []},
            started_at: started
          })

          advance(put_state(ctx, step, []), successor(ctx, step))
        end)

      count ->
        [child | _] = step.steps
        dispatched = min(step.max_concurrency, count)

        transact(fn ->
          record!(ctx, step, %{
            step_kind: :map,
            input: %{"count" => count},
            checks: dispatched,
            outcome: nil,
            started_at: started,
            finished_at: nil
          })

          for item <- 0..(dispatched - 1), do: enqueue!(ctx.run.id, child.name, item: item)
        end)
    end
  end

  defp items(state, %Step{over: {source, key}}) do
    case get_in(state, [to_string(source), to_string(key)]) do
      items when is_list(items) -> items
      _none -> []
    end
  end

  defp run_child(ctx, map, child) do
    items = items(ctx.state, map)
    ctx = %{ctx | state: Map.put(ctx.state, "item", Enum.at(items, ctx.item))}
    started = Clock.now()

    case body(ctx, child, started) do
      {:ok, output} ->
        transact(fn ->
          record!(ctx, child, %{output: output, started_at: started})
          join(ctx, map, child, length(items))
        end)

      {:submitted, _job_ref} ->
        failed(ctx, child, {:error, :job_in_map})

      failure ->
        failed(ctx, child, failure)
    end
  end

  defp join(ctx, map, child, count) do
    run_id = ctx.run.id

    stage =
      Stage
      |> Ash.Query.filter(run_id == ^run_id and role == ^map.name and is_nil(item))
      |> Ash.Query.sort(attempt: :desc)
      |> Ash.Query.limit(1)
      |> Ash.Query.lock("FOR UPDATE")
      |> Ash.read_one!(authorize?: false)

    if is_nil(stage.finished_at), do: joined(ctx, map, child, count, stage), else: :ok
  end

  defp joined(ctx, map, child, count, stage) do
    stage =
      if stage.checks < count do
        enqueue!(ctx.run.id, child.name, item: stage.checks, attempt: stage.attempt)
        Engine.settle_step!(stage, %{checks: stage.checks + 1}, scope: ctx.scope)
      else
        stage
      end

    children = children(ctx.run.id, child, stage)

    if length(children) == count do
      standings = standings(ctx, child, children)

      case Enum.find(children, &(standings[&1.id] not in [:approved, :skipped])) do
        %Stage{} = undecided ->
          ask!(ctx, child, undecided)

        nil ->
          results =
            children
            |> Enum.reject(&(standings[&1.id] == :skipped))
            |> StageProducts.load()
            |> Enum.map(&StageProducts.get(&1, :output))

          stage =
            Engine.settle_step!(
              stage,
              %{output: %{"results" => results}, outcome: :ok, finished_at: Clock.now()},
              scope: ctx.scope
            )

          settled!(%{ctx | item: nil}, map, stage)
      end
    end
  end

  defp children(run_id, child, map_stage) do
    since = map_stage.inserted_at

    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and role == ^child.name and not is_nil(item) and
        not is_nil(finished_at) and inserted_at >= ^since
    )
    |> Ash.Query.sort(item: :asc, attempt: :asc)
    |> Ash.read!(authorize?: false)
    |> Enum.reduce(%{}, &Map.put(&2, &1.item, &1))
    |> Map.values()
    |> Enum.sort_by(& &1.item)
  end

  defp standings(_ctx, %Step{ask: nil}, children), do: Map.new(children, &{&1.id, :approved})

  defp standings(ctx, _child, children) do
    gates = gates_on(Enum.map(children, & &1.id))
    Map.new(children, &{&1.id, Steps.standing(ctx.module, &1, gates)})
  end

  defp check(ctx, step, stage) do
    now = Clock.now()
    started = (stage && stage.started_at) || now
    context = context(ctx, step, started)

    case deadline(ctx, step, stage, context) do
      {:ok, deadline} -> watch(ctx, step, stage, {started, now, context}, deadline)
      {:error, reason} -> failed(ctx, step, {:error, reason})
    end
  end

  defp watch(ctx, step, stage, {started, now, context}, deadline) do
    case condition(ctx, step, stage, context) do
      {:met, output, input} ->
        waited(ctx, step, started, now)

        transact(fn ->
          ctx = wake!(ctx)
          settle_wait!(ctx, step, stage, %{output: output, input: input, started_at: started})
          advance(put_state(ctx, step, output), successor(ctx, step))
        end)

      {:failed, reason} ->
        failed(ctx, step, {:error, reason})

      :unmet ->
        if deadline && DateTime.compare(now, deadline) != :lt do
          waited(ctx, step, started, now)

          transact(fn ->
            ctx = wake!(ctx)

            settle_wait!(ctx, step, stage, %{
              output: %{"deadline_passed" => true},
              input: nil,
              started_at: started
            })

            advance(ctx, named(ctx, step.on_deadline))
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
  defp deadline(_ctx, _step, %Stage{deadline_at: %DateTime{} = at}, _context), do: {:ok, at}

  defp deadline(_ctx, %Step{deadline: ms}, _stage, context) when is_integer(ms),
    do: {:ok, DateTime.add(context.started_at, ms, :millisecond)}

  defp deadline(ctx, %Step{deadline: {module, function}}, nil, context) do
    case apply(module, function, [ctx.state, context]) do
      %DateTime{} = at -> {:ok, at}
      _not_a_moment -> {:error, {:deadline_not_a_moment, {module, function}}}
    end
  end

  defp deadline(_ctx, _step, _stage, _context), do: {:ok, nil}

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

    transact(fn ->
      if stage do
        Engine.settle_step!(stage, %{checks: stage.checks + 1, wake_at: due}, scope: ctx.scope)
      else
        record!(ctx, step, %{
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

      if due, do: enqueue!(ctx.run.id, step.name, at: due)
    end)
  end

  defp next_check(%Step{on: {:signal, _name}}, _started, _now), do: nil

  defp next_check(%Step{on: {:timer, ms}}, started, _now),
    do: DateTime.add(started, ms, :millisecond)

  defp next_check(%Step{every: every}, _started, now), do: DateTime.add(now, every, :millisecond)

  defp earliest(nil, other), do: other
  defp earliest(one, nil), do: one
  defp earliest(one, other), do: Enum.min([one, other], DateTime)

  defp settle_wait!(ctx, step, nil, attrs) do
    record!(ctx, step, %{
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

  defp wake!(%{run: %Run{state: :waiting} = run} = ctx) do
    :ok = Admission.occupy(run, scope: ctx.scope)
    %{ctx | run: Engine.wake_run!(run, %{}, scope: ctx.scope)}
  end

  defp wake!(ctx), do: ctx

  defp start_child(ctx, step) do
    {:flow, flow} = step.executor
    [first | _] = Info.steps(flow)
    run = ctx.run

    transact(fn ->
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

      enqueue!(child.id, first.name)
      started(ctx, step, child)
    end)
  end

  defp started(ctx, %Step{detached: true} = step, child) do
    output = %{"child_run_id" => child.id}

    record!(ctx, step, %{step_kind: :flow, input: output, output: output, started_at: Clock.now()})

    advance(put_state(ctx, step, output), successor(ctx, step))
  end

  defp started(ctx, step, child) do
    record!(ctx, step, %{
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
  defp join_detached(ctx, :complete), do: ctx

  defp join_detached(ctx, %Step{name: name}) do
    ctx.module
    |> Info.steps()
    |> Enum.filter(&(&1.detached and &1.joins_at == name))
    |> Enum.reduce(ctx, &join_child/2)
  end

  defp join_child(detached, ctx) do
    case ctx.state[to_string(detached.name)] do
      %{"child_run_id" => child_id} = started when not is_map_key(started, "state") ->
        outcome = join(ctx.run, child_id)
        stage = stage(ctx.run.id, detached, nil, nil)
        Engine.settle_step!(stage, %{output: outcome}, scope: ctx.scope)
        put_state(ctx, detached, outcome)

      _joined_or_skipped ->
        ctx
    end
  end

  @doc """
  Admits a run of `flow` on `input` as a detached child of `parent`, of any
  origin, and enqueues its first step without waiting for it
  (`engine/FR-607`). `parent:` is `:cancel` (the default: the child stops
  when the parent ends) or `:detach`.
  """
  @spec start_detached(Run.t(), module(), map(), keyword()) :: {:ok, Run.t()} | {:error, term()}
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
           {:ok, _job} <- enqueue(child.id, first.name) do
        {:ok, child}
      end
    end)
    |> case do
      {:ok, {:ok, child}} -> {:ok, child}
      {:ok, %Run{} = child} -> {:ok, child}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  A detached child's outcome at its join (`engine/FR-607`): its state and the
  result of the last step it finished, a child still running cancelled first.
  """
  @spec join(Run.t(), String.t()) :: %{String.t() => term()}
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

  defp record!(ctx, step, attrs) do
    ctx
    |> row(step, attrs)
    |> Engine.record_step!(scope: ctx.scope)
  end

  defp row(ctx, step, attrs) do
    Map.merge(
      %{
        run_id: ctx.run.id,
        role: step.name,
        attempt: ctx.attempt,
        item: ctx.item,
        variant: Map.get(ctx, :variant),
        step_kind: :step,
        input: if(ctx.patch == %{}, do: %{}, else: %{"patch" => ctx.patch}),
        key: if(step.kind == :step, do: key(ctx, step)),
        outcome: :ok,
        finished_at: Clock.now(),
        actor_ref: RecordActor.reference(ctx.scope.actor, ctx.run.tenant_id),
        action_ref: action_ref(step.executor)
      },
      attrs
    )
  end

  defp action_ref({:action, resource, action}),
    do: %{"resource" => inspect(resource), "action" => to_string(action)}

  defp action_ref(_executor), do: nil

  defp key(ctx, step) do
    reads = Enum.map(step.inputs || [], &to_string/1)

    Digest.canonical(%{
      "step" => to_string(step.name),
      "version" => version(step),
      "input" => ctx.state["input"],
      "item" => ctx.state["item"],
      "reads" => Map.take(ctx.state, reads)
    })
  end

  defp version(%Step{executor: {:run, module}}) do
    if Code.ensure_loaded?(module) and function_exported?(module, :version, 0),
      do: inspect(module.version()),
      else: nil
  end

  defp version(_step), do: nil

  defp flush(_ctx, []), do: :ok

  defp flush(ctx, buffer) do
    rows =
      buffer
      |> Enum.reverse()
      |> Enum.map(fn {step, output, started} ->
        row(ctx, step, %{output: output, started_at: started})
      end)

    %Ash.BulkResult{status: :success} =
      Ash.bulk_create(rows, Stage, :record_step,
        scope: ctx.scope,
        return_errors?: true,
        stop_on_error?: true
      )

    :ok
  end

  defp complete!(ctx) do
    {:ok, _run} = Engine.complete_run(ctx.run, %{}, scope: ctx.scope)
    :ok
  end

  defp enqueue!(run_id, step, opts \\ []) do
    {:ok, job} = enqueue(run_id, step, opts)
    job
  end

  defp transact(fun) do
    case Events.transact(@resources, fn -> {:ok, fun.()} end) do
      {:ok, _done} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp stage(run_id, %Step{name: name, was: was}, item, variant) do
    roles = [name | was]

    Stage
    |> Ash.Query.filter(run_id == ^run_id and role in ^roles)
    |> at_item(item)
    |> at_variant(variant)
    |> Ash.Query.sort(attempt: :desc, inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
  end

  defp at_item(query, nil), do: Ash.Query.filter(query, is_nil(item))
  defp at_item(query, item), do: Ash.Query.filter(query, item == ^item)

  defp at_variant(query, nil), do: Ash.Query.filter(query, is_nil(variant))
  defp at_variant(query, variant), do: Ash.Query.filter(query, variant == ^variant)

  defp state(run, module) do
    run_id = run.id

    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and not is_nil(finished_at) and is_nil(item) and is_nil(variant)
    )
    |> Ash.Query.distinct([:role])
    |> Ash.Query.distinct_sort(inserted_at: :desc, id: :desc)
    |> Ash.Query.select([:id, :role, :step_kind])
    |> Ash.read!(authorize?: false)
    |> then(fn stages ->
      outputs = stages |> Enum.map(& &1.id) |> StageProducts.of(:output)

      Map.new(stages, &{current_name(module, &1.role), result_of(&1.step_kind, outputs[&1.id])})
    end)
    |> then(&Map.merge(%{"input" => run.input}, &1))
  end

  defp current_name(module, role) do
    case Info.resolve(module, role) do
      {:step, step} -> to_string(step.name)
      _other -> to_string(role)
    end
  end

  defp result_of(:map, %{"results" => results}), do: results
  defp result_of(_kind, output), do: output

  defp put_new(map, _key, nil), do: map
  defp put_new(map, key, value), do: Map.put(map, key, value)
end
