defmodule Lagrange.Engine.Workers.StageWorker do
  @moduledoc """
  Executes one role's stage of one run, durably.

  ⚠️ It is not a per-tenant worker: the tenant comes from the
  run, never from `args`, so a replayed job cannot run against a stale tenant.

  A job means *advance this stage*. The stage row is found or created by its
  `(run, role, pass, attempt)` identity, so a replayed or retried job resumes rather
  than restarts, and the database arbitrates across nodes.

  This job starts a stage; it does not run it. `Lagrange.Engine.StageRunner` takes
  the run's stage lease, starts the stage under the node's capped supervisor and
  returns, so a running stage holds no queue slot. A stage that ends while the
  job still waits is settled here; a later one through
  `Lagrange.Engine.Workers.SettleStageWorker` (`settle/2`).

  - A stage is settled exactly once: a compare-and-swap decides who settles.
  - One stage runs on one node: a live lease another holder has snoozes the
    start job.
  - A stage whose node stopped is resumed from its lapsed lease, at most
    `resume_allowance` times; past that the run is stranded.
  - A restart of the same stage enqueues under a `generation` of its own.

  Two bounds: the silence deadline
  (`Lagrange.Engine.Models.silence_ms/0`), judged against
  `Lagrange.Engine.StageClock`'s `last_progress_at` and recorded `:timeout`; and the
  per-role stage ceiling (`Lagrange.Engine.Models.bounds/1`), judged against
  `started_at` and recorded `:stage_ceiling`. A busy stage may run for hours; a
  silent one may not. The stage task is shut down
  (`Lagrange.Engine.StageExecution`) before the cause is recorded.

  A run that terminates for a named cause is work completed: the job returns
  `:ok`. Retries are for the job failing, not the run.

  Uniqueness on `(run_id, role, pass, attempt, generation)` with `period: :infinity`
  refuses a second successor job from a retried handoff. With
  `Lagrange.Engine.Stage`'s identity and the handoff guard in
  `Lagrange.Engine.StageSettlement`, three guards stop three duplicates.
  """
  @moduledoc tier: :internal
  use Oban.Worker,
    queue: :stages,
    max_attempts: 3,
    # `generation` tells a deliberate restart of the same stage (a lapsed
    # lease's resume, a resumed pause) from a duplicate enqueue: a completed
    # job keeps its keys forever, so without it a restart would be refused.
    unique: [keys: [:run_id, :role, :pass, :attempt, :generation], period: :infinity]

  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.RunWorkspace
  alias Lagrange.Engine.Checks
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Directives
  alias Lagrange.Engine.EnvironmentConflict
  alias Lagrange.Engine.Executor
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Reuse
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.StageRunner

  import Ecto.Query, only: [from: 2]
  require Logger

  # The waits for an environment another run is using that are quick, because
  # most conflicts are one stage long. A holder parked for a decision holds it
  # for a gate's whole wait (`environment_wait_limit/0`), so later waits are
  # longer, not fewer.
  #
  # ⚠️ The counter lives in `Oban.Job.meta`, not in `attempt`, which counts
  # failures too. `meta` survives a snooze and a retry; `args` is out because the
  # uniqueness keys read it.
  @environment_waits 5

  @environment_wait_seconds 30

  @parked_wait_seconds 60

  # What a holder may take beyond its gate's deadline: the expiry sweep, and a
  # stage's tail.
  @parked_grace_seconds 3600

  @environment_waits_key "environment_waits"

  # Shorter than the environment wait: a capacity refusal clears whenever any of
  # the tenant's runs ends or the ring comes round. A freed slot can sit idle for
  # up to this long, so it is short; each poll is one indexed query.
  @admission_wait_seconds 5

  # A missing credential is the operator's to supply; polling it faster buys
  # nothing, and each poll is one environment read.
  @harness_wait_seconds 30

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"flow" => true} = args} = job) do
    :ok = Lagrange.Tracing.set_attributes(%{"lagrange.run_id": args["run_id"]})
    job |> Lagrange.Engine.Flow.Runner.perform() |> on_clock(job)
  end

  def perform(%Oban.Job{args: args} = job) do
    :ok = Lagrange.Tracing.set_attributes(%{"lagrange.run_id": args["run_id"]})

    # ⚠️ Split in two: above, no run or scope to record an ending on; below,
    # every exit of `advance/5` goes through `settle_ending/5`.
    with {:ok, run} <- fetch_run(args["run_id"]),
         # ⚠️ Scope before anything is written, derived from the run, and read before
         # the role, because reading the role can end the run. See `role/3`.
         {:ok, scope} <- Context.step_scope(run),
         {:ok, role} <- role(args, run, scope) do
      run
      |> advance(role, scope, args, job)
      |> settle_ending(run, role, scope, job)
      |> on_clock(job)
    else
      {:cancel, reason} -> {:cancel, reason}
      {:error, reason} -> {:cancel, reason}
    end
  end

  defp on_clock({:snooze, seconds}, %Oban.Job{} = job) do
    if Lagrange.Engine.Clock.bound?() do
      {:ok, _job} =
        job.args
        |> new(
          meta: job.meta,
          max_attempts: job.max_attempts,
          unique: false,
          scheduled_at: Lagrange.Engine.Clock.in_ms(seconds * 1000)
        )
        |> Lagrange.Tracing.insert_job()

      :ok
    else
      {:snooze, seconds}
    end
  end

  defp on_clock(result, _job), do: result

  defp advance(run, role, scope, args, job) do
    with {:ok, run} <- ensure_running(run, role, scope, job),
         {:ok, role_module} <- implemented(run, {role, pass(args, role)}, scope),
         # ⚠️ No sandbox is provisioned here: the studio's environment start
         # provisions for the preview. Preflight runs before the stage row and any
         # invocation, so a refused run is never one already paid for.
         :ok <- preflight(run, {role, pass(args, role)}, scope),
         :ok <- preconditions(run, {role, pass(args, role)}, args["attempt"] || 1, scope),
         {:ok, stage, disposition} <- ensure_stage(run, role, args, scope),
         {:ok, context} <- Context.new(run, stage, role_module) do
      # The stage runs under the node's cap and its lease,
      # not in this job. See `Lagrange.Engine.StageRunner.run/3`.
      context = %{context | resumed?: args["resume"] == true, resumed_from: resumed_from(args)}
      StageRunner.run(context, disposition, start_meta(args, job))
    else
      {:snooze, seconds} -> {:snooze, seconds}
      {:cancel, reason} -> {:cancel, reason}
      # ⚠️ Retried, not cancelled like `{:error, _}`: waiting changes the
      # answer. No step above returns it yet; it keeps `perform/1`'s contract.
      {:retry, reason} -> {:error, reason}
      {:error, reason} -> {:cancel, reason}
    end
  end

  # `Lagrange.Engine.Pause.resume/3` relaunches under the generation `"p<gate id>"`.
  defp resumed_from(%{"generation" => "p" <> _gate_id}), do: :pause
  defp resumed_from(_args), do: nil

  # A worker that gives up on a run records the ending before it stops: every
  # exit of `advance/5` comes through here, and the terminal write happens
  # before the return value discards the job.
  #
  # ⚠️ Every clause returns its input unchanged, so the retry policy is not
  # changed here; raising `max_attempts` would not record a lost run either.
  defp settle_ending({:cancel, reason}, run, role, scope, _job) do
    # ⚠️ Not for a quiet cancel: a parked run waits on a person, and gate expiry
    # and the stranding sweep own it. A paused run was stopped by
    # `Lagrange.Engine.Pause.request/2`, not by a role fault.
    if !quiet_cancel?(reason) do
      record_ending(run, role, scope, :unexpected_fault, "refused with #{inspect(reason)}")
    end

    {:cancel, reason}
  end

  # ⚠️ Only on the last attempt ("exhausting attempts is its own ending"):
  # an earlier `{:error, _}` is a run Oban comes back for, and on the last
  # one nothing does, so the run would sit `:running` forever.
  #
  # ⚠️ The attempt is the stage's: a stage retried by a new start job
  # (`settle/2`) carries the tries it spent in `args["tries"]`.
  defp settle_ending({:error, reason}, run, role, scope, job) do
    attempt = tries(job.args) + job.attempt

    if attempt >= job.max_attempts do
      record_ending(
        run,
        role,
        scope,
        :attempts_exhausted,
        "failed on attempt #{attempt} of #{job.max_attempts} with #{inspect(reason)}"
      )
    end

    {:error, reason}
  end

  # `:ok`, `{:snooze, _}`, and anything else a stage answers with. A snooze is
  # the run still holding something that will advance it -- this job, coming
  # back -- and must write nothing at all.
  defp settle_ending(other, _run, _role, _scope, _job), do: other

  @doc """
  Whether a cancel reason records no ending: a parked run waiting on a
  person, reached by a gate or by a pause. See `settle_ending/5`.
  """
  @spec quiet_cancel?(term()) :: boolean()
  def quiet_cancel?({:run_not_executable, _id, _state}), do: true
  def quiet_cancel?({:run_paused, _id}), do: true
  def quiet_cancel?({:held_at, _gate}), do: true
  def quiet_cancel?(_reason), do: false

  @doc """
  Settles a stage that ended after its start job had returned:
  the body of `Lagrange.Engine.Workers.SettleStageWorker`.

  `args["summary"]` is what the stage's waiter wrote (`StageRunner`), and it
  gets the handling `settle_ending/5` gives the same answer in a start job:

  - `ok`: nothing; the stage settled and handed off on its own.
  - `cancel`: records `:unexpected_fault`, unless the cancel is quiet.
  - `error`: while tries are left, a new start job for the same stage with
    the tries counted; on the last, `:attempts_exhausted`.
  - `snooze`: a new start job for the same stage, that much later.
  """
  @spec settle(map(), Oban.Job.t()) :: :ok | {:cancel, term()} | {:error, term()}
  def settle(%{"summary" => summary, "start" => start} = args, %Oban.Job{} = job) do
    with {:ok, run} <- fetch_run(args["run_id"]),
         {:ok, scope} <- Context.step_scope(run),
         {:ok, role} <- role(start, run, scope) do
      settle_summary(summary, start, run, role, scope, job)
    end
  end

  defp settle_summary(%{"outcome" => "cancel"} = summary, _start, run, role, scope, _job) do
    if !summary["quiet"] do
      record_ending(run, role, scope, :unexpected_fault, "refused with #{summary["reason"]}")
    end

    :ok
  end

  defp settle_summary(%{"outcome" => "error"} = summary, start, run, role, scope, _job) do
    attempt = start["tries"]

    if attempt >= start["max_attempts"] do
      record_ending(
        run,
        role,
        scope,
        :attempts_exhausted,
        "failed on attempt #{attempt} of #{start["max_attempts"]} with #{summary["reason"]}"
      )

      :ok
    else
      restart(run, role, start, tries: attempt, generation: "t#{attempt}")
    end
  end

  # The snoozed start job's own tries are not spent: a snooze is waiting.
  defp settle_summary(%{"outcome" => "snooze"} = summary, start, run, role, _scope, job) do
    restart(run, role, start,
      tries: max(start["tries"] - 1, 0),
      generation: "z#{job.id}",
      schedule_in: summary["seconds"]
    )
  end

  defp settle_summary(_ok, _start, _run, _role, _scope, _job), do: :ok

  # The same stage again: its `(run, role, pass, attempt)`, so `ensure_stage/4`
  # finds its row, under a generation of its own.
  defp restart(run, role, start, opts) do
    opts = [attempt: start["attempt"] || 1, pass: start["pass"]] ++ opts

    case enqueue(run, role, start["input"] || %{}, opts) do
      {:ok, _job} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  # What a stage's waiter hands to a settle job: enough to restart the stage,
  # and the tries spent, this job's included.
  defp start_meta(args, job) do
    %{
      "role" => args["role"],
      "pass" => args["pass"],
      "attempt" => args["attempt"] || 1,
      "input" => args["input"] || %{},
      "tries" => tries(args) + job.attempt,
      "max_attempts" => job.max_attempts
    }
  end

  defp tries(%{"tries" => tries}) when is_integer(tries) and tries >= 0, do: tries
  defp tries(_args), do: 0

  # ⚠️ Re-read, then written: `implemented_role/3` and a refusing preflight hook
  # already wrote a more specific cause, and re-reading keeps this idempotent
  # rather than a second, vaguer ending.
  #
  # ⚠️ `detail` is logged, not written: `:fail` accepts no such input, and a
  # refused write would leave the run `:running`.
  defp record_ending(run, role, scope, cause, detail) do
    with {:ok, %Run{state: state} = fresh} <- Ash.get(Run, run.id, authorize?: false),
         false <- state in Run.terminal_states() do
      case Engine.fail_run(fresh, cause, %{failed_stage: role}, scope: scope) do
        {:ok, _ended} ->
          Logger.warning("agents: run #{run.id} ended as #{cause}: #{detail}")
          :ok

        {:error, reason} ->
          # Logged rather than swallowed: a run this worker could not end must not
          # disappear behind the job's `cancel`.
          Logger.error(
            "agents: run #{run.id} was given up on as #{cause} (#{detail}) and " <>
              "could not be ended: #{inspect(reason)}"
          )

          :error
      end
    else
      _already_ended_or_gone -> :ok
    end
  end

  # Runs whatever this stage declares, in declared order, and stops at the first
  # refusal.
  #
  # ⚠️ The engine does not interpret a hook: it returns `:ok` or
  # `{:refuse, cause, reason}`, and a new fact is a row in
  # `Lagrange.Engine.Pipeline.stages/0`, not an edit here.
  #
  # A refusal terminates the run and cancels the job: a cancelled job alone
  # leaves the run `running` with nothing to advance it.
  defp preflight(run, {role, _pass} = step, scope) do
    Enum.reduce_while(Pipeline.preflight(run, step), :ok, fn {module, function}, :ok ->
      case apply(module, function, [run, step, scope]) do
        :ok ->
          {:cont, :ok}

        {:refuse, cause, reason} ->
          _ = Engine.fail_run(run, cause, %{failed_stage: role}, scope: scope)

          {:halt, {:cancel, reason}}
      end
    end)
  end

  # The stage's declared preconditions, judged and recorded ahead of its row
  # (`agents/FR-411`). A finished stage was judged when it began, so a second
  # job for it judges nothing (`engine/FR-427`). A refusing check that names a
  # harm ends the run with its cause and cancels the job; a blocking one that
  # names a gate parks the run there, quietly: the person's answer is what
  # moves it on.
  defp preconditions(run, step, attempt, scope) do
    case existing_stage(run, step, attempt, scope) do
      {:ok, %Engine.Stage{finished_at: %DateTime{}}} -> :ok
      _unfinished_or_none -> judge_preconditions(run, step, scope)
    end
  end

  defp judge_preconditions(run, {role, _pass} = step, scope) do
    case Checks.before(run, step, scope) do
      {:go_on, _carried} ->
        :ok

      {:end, cause, detail} ->
        _ = Engine.fail_run(run, cause, %{failed_stage: role}, scope: scope)
        {:cancel, detail}

      {:hold, gate} ->
        hold(run, gate, scope)
    end
  end

  # Opens `gate` on the run's stage whose row declares it. A pipeline with no
  # such stage has nowhere to park the run, and the person is not made to wait
  # on a question nobody can ask: the stage goes on.
  defp hold(run, gate, scope) do
    with {:ok, stages} <- Engine.list_stages_for_run(run.id, scope: scope),
         %Engine.Stage{} = stage <-
           stages
           |> Enum.filter(&(Pipeline.stage_for(&1) && Pipeline.stage_for(&1).gate == gate))
           |> Enum.max_by(& &1.attempt, fn -> nil end),
         {:ok, _gate} <-
           Pipeline.open_gate(stage, gate, awaited: %{"stage_id" => stage.id}, scope: scope) do
      {:cancel, {:held_at, gate}}
    else
      _nowhere_to_hold ->
        Logger.warning("agents: run #{run.id} has no stage to hold at #{inspect(gate)}; going on")
        :ok
    end
  end

  # ⚠️ A step with no implementation terminates the run as `:not_implemented`,
  # not the general fault `settle_ending/5` would write, and only after
  # `ensure_running/4`: the platform did attempt the stage.
  defp implemented(run, {role, _pass} = step, scope) do
    case Executor.implementation(Pipelines.for_run(run), step) do
      {:ok, module} ->
        {:ok, module}

      {:error, reason} ->
        _ =
          Engine.fail_run(run, :not_implemented, %{failed_stage: role}, scope: scope)

        {:cancel, reason}
    end
  end

  @doc """
  Builds the job that advances `role`'s stage of `run`. `role` may be a
  `{role, pass}` step, which names the pass.

  `input` is the stage's recorded handoff and is written onto the
  stage row rather than read back off a predecessor at execution time.

  Options: `:attempt` (default 1); `:pass`, the pass of a role with several
  rows (default: the role's first, `Lagrange.Engine.Pipeline.first_pass/1`);
  `:generation` (default `"0"`), which a
  deliberate restart of the same stage sets so its job is not refused as a
  duplicate of the one that started it; `:tries` (default 0), the failed
  tries the stage already spent in earlier start jobs; `:schedule_in`;
  `:resume` (default false), set when a stage whose node stopped is
  resumed, so the role picks up the stage's session.
  """
  @spec enqueue(Run.t() | String.t(), atom() | {atom(), atom() | nil}, map(), keyword()) ::
          {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(run_or_id, role, input \\ %{}, opts \\ [])

  def enqueue(run_or_id, {role, pass}, input, opts),
    do: enqueue(run_or_id, role, input, Keyword.put(opts, :pass, pass))

  def enqueue(run_or_id, role, input, opts) do
    run_id = run_id(run_or_id)

    %{
      "run_id" => run_id,
      "role" => to_string(role),
      "attempt" => Keyword.get(opts, :attempt, 1),
      "input" => input,
      "generation" => Keyword.get(opts, :generation, "0"),
      "tries" => Keyword.get(opts, :tries, 0),
      "resume" => Keyword.get(opts, :resume, false)
    }
    |> put_pass(Keyword.get(opts, :pass))
    |> new(schedule(opts[:schedule_in]))
    # `Oban.insert/1` when tracing is off. When on, the stage's job continues
    # the enqueuer's trace instead of starting one.
    |> Lagrange.Tracing.insert_job()
  end

  defp schedule(nil), do: []
  defp schedule(seconds), do: [scheduled_at: Lagrange.Engine.Clock.in_ms(seconds * 1000)]

  # Absent rather than nil for a role's only or first pass, so a job enqueued
  # before passes existed and one enqueued now have the same uniqueness keys.
  defp put_pass(args, nil), do: args
  defp put_pass(args, pass), do: Map.put(args, "pass", to_string(pass))

  @doc """
  Whether a start job for `role`'s stage of `run_id` is waiting to run: one
  that will begin that stage without anyone enqueueing another.

  ⚠️ An `executing` job does not count. Nothing rescues a job whose node died
  mid-run, so an executing row is no promise that the stage will move.
  """
  @spec queued?(String.t(), atom()) :: boolean()
  def queued?(run_id, role) when is_binary(run_id) and is_atom(role) do
    worker = inspect(__MODULE__)
    role = to_string(role)

    Lagrange.Resource.repo().exists?(
      from(j in Oban.Job,
        where:
          j.worker == ^worker and
            j.state in ["available", "scheduled", "retryable"] and
            fragment("?->>'run_id' = ?", j.args, ^run_id) and
            fragment("?->>'role' = ?", j.args, ^role)
      )
    )
  end

  defp fetch_run(run_id) when is_binary(run_id) do
    case Ash.get(Run, run_id, authorize?: false) do
      {:ok, run} -> {:ok, run}
      {:error, _reason} -> {:cancel, {:run_not_found, run_id}}
    end
  end

  defp fetch_run(_run_id), do: {:cancel, :run_id_missing}

  # The slot is claimed here, in the caller: a refused claim
  # means *wait*, and only a job can wait. The release, which cannot be
  # refused, is `Lagrange.Engine.Changes.ReleaseTenantSlot` on the resource.
  #
  # ⚠️ Claim and start are two statements; a crash between them leaves a slot
  # held by a run that never started. The reconciler finds it through
  # `Run.holds_tenant_slot?`, which is why that flag is not derived.
  defp ensure_running(%Run{state: :admitted} = run, role, scope, job) do
    with :ok <- harness_credentialed(run),
         :ok <- Admission.claim(run, scope: scope) do
      started(run, role, scope, job)
    else
      {:wait, seconds} ->
        {:snooze, seconds}

      # Admitted and waiting, not dropped. A snooze burns no attempt.
      #
      # ⚠️ Unbounded: a tenant capped at zero waits forever by design. The ring
      # in `Lagrange.Engine.Admission` bounds everyone else's wait.
      {:error, refusal} when refusal in [:at_capacity, :not_my_turn] ->
        {:snooze, @admission_wait_seconds}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp ensure_running(%Run{state: :running} = run, _role, _scope, _job), do: {:ok, run}

  # A parked or terminal run must not execute. `:cancel` rather than `:error`:
  # neither state becomes runnable by waiting, so retrying only burns attempts.
  defp ensure_running(%Run{state: state} = run, _role, _scope, _job),
    do: {:cancel, {:run_not_executable, run.id, state}}

  # `model-access/FR-038`: a harness with no credential holds the run before it
  # takes a slot. The driver's own answer, so a double with no `availability/0`
  # is taken as able. A run whose organization holds its own key does not wait:
  # the key is the credential its launches use (`model-access/FR-039`).
  defp harness_credentialed(run) do
    driver = Lagrange.Engine.Harness.driver()

    with true <- is_atom(driver) and not is_nil(driver),
         false <- Lagrange.Engine.Harness.tenant_funded?(to_string(run.tenant_id)),
         {:module, _} <- Code.ensure_loaded(driver),
         true <- function_exported?(driver, :availability, 0),
         %{available?: false} = availability <- driver.availability() do
      Logger.warning(
        "run #{run.id} waits: the delegated harness is unavailable " <>
          "(#{inspect(availability.reason)}); it starts when it can authenticate"
      )

      {:wait, @harness_wait_seconds}
    else
      _able_or_unknown -> :ok
    end
  end

  # ⚠️ The slot goes back before the failure is classified: `contended/4` may
  # snooze or terminate, and neither should hold the tenant's capacity.
  defp started(run, role, scope, job) do
    case Engine.start_run(run, %{current_stage: role}, scope: scope) do
      {:ok, run} ->
        {:ok, run}

      {:error, reason} ->
        _ = Admission.release(run)
        contended(run, reason, scope, job)
    end
  end

  # The partial unique index on `(environment_id)` for live
  # states refuses the start, so the decision holds across nodes.
  #
  # ⚠️ Classified by `Lagrange.Engine.EnvironmentConflict.conflict?/1`, not a
  # catch-all: a thread that already has a run never resolves by
  # waiting, and would snooze forever.
  defp contended(run, reason, scope, job) do
    cond do
      not EnvironmentConflict.conflict?(reason) ->
        {:error, reason}

      environment_waits(job) < environment_wait_limit() ->
        wait_for_environment(job)

      true ->
        # The run is still `:admitted`, which is why `:fail` accepts that state --
        # see `Lagrange.Engine.Run`.
        _ =
          Engine.fail_run(run, :environment_conflict, %{failed_stage: run.starting_stage},
            scope: scope
          )

        {:cancel, {:environment_conflict, RunWorkspace.environment_id(run)}}
    end
  end

  # Quick waits, then one per `@parked_wait_seconds` for as long as a holder can
  # hold: a gate's wait and its grace.
  defp environment_wait_limit do
    @environment_waits +
      ceil((Gates.wait_seconds() + @parked_grace_seconds) / @parked_wait_seconds)
  end

  # ⚠️ Read defensively: `meta` is writable by hand, and an unreadable counter
  # means "no waits recorded", never a crash in a conflict handler.
  defp environment_waits(%Oban.Job{meta: %{@environment_waits_key => count}})
       when is_integer(count) and count >= 0,
       do: count

  defp environment_waits(%Oban.Job{}), do: 0

  # The counter is written **before** the snooze is returned, because the snooze
  # is what ends this attempt: a write after it would never happen.
  defp wait_for_environment(%Oban.Job{id: id, meta: meta} = job) when is_integer(id) do
    waited = Map.put(meta, @environment_waits_key, environment_waits(job) + 1)

    _ =
      Lagrange.Resource.repo().update_all(from(j in Oban.Job, where: j.id == ^id),
        set: [meta: waited]
      )

    {:snooze, environment_wait_seconds(job)}
  end

  # A job with no row (`perform/1` called directly) has nowhere to keep a count;
  # it still waits.
  defp wait_for_environment(%Oban.Job{} = job), do: {:snooze, environment_wait_seconds(job)}

  defp environment_wait_seconds(%Oban.Job{} = job) do
    if environment_waits(job) < @environment_waits,
      do: @environment_wait_seconds,
      else: @parked_wait_seconds
  end

  # Found or created by identity. See the moduledoc on why the database decides.
  defp ensure_stage(run, role, args, scope) do
    attempt = args["attempt"] || 1
    pass = pass(args, role)

    case existing_stage(run, {role, pass}, attempt, scope) do
      {:ok, stage} ->
        {:ok, stage, :resumed}

      :none ->
        # ⚠️ A delivery boundary: the handoff and the Coder's
        # repair turn both arrive here as a new stage row. One seam, not two.
        case Directives.deliver(run.id, [scope: scope], fn directives ->
               attrs = %{
                 run_id: run.id,
                 role: role,
                 pass: pass,
                 attempt: attempt,
                 input:
                   (args["input"] || %{})
                   |> Map.merge(
                     Pipelines.declared_inputs(Pipelines.prompt_source(run), role, %{
                       run: run,
                       ash: [scope: scope]
                     })
                   )
                   |> Directives.fold(directives)
               }

               attrs
               |> Map.put(:key, run |> Reuse.stage_key(attrs) |> key_string())
               |> Engine.begin_stage(scope: scope)
             end) do
          {:ok, stage} ->
            {:ok, stage, :created}

          # Lost the race to another attempt: the row it created is the one to
          # use, so re-read rather than fail. `:resumed`, and the distinction is
          # the point -- the winner emitted `stage_started` already.
          {:error, _reason} ->
            case existing_stage(run, {role, pass}, attempt, scope) do
              {:ok, stage} -> {:ok, stage, :resumed}
              :none -> {:error, {:stage_not_creatable, run.id, role, attempt}}
            end
        end
    end
  end

  defp key_string(nil), do: nil
  defp key_string(key), do: Lagrange.Engine.Key.to_string(key)

  # ⚠️ A row with no pass is its role's first pass: it was recorded before
  # passes existed (`Lagrange.Engine.Pipeline.stage_for/1`).
  defp existing_stage(run, {role, pass}, attempt, scope) do
    first = Pipeline.first_pass(role)

    case Engine.list_stages_for_run(run.id, scope: scope) do
      {:ok, stages} ->
        case Enum.find(
               stages,
               &(&1.role == role and (&1.pass || first) == pass and &1.attempt == attempt)
             ) do
          nil -> :none
          stage -> {:ok, stage}
        end

      {:error, _reason} ->
        :none
    end
  end

  # The pass named by the job, matched against the enum's values for the
  # reason `role/3` gives; a job naming none, or one the pipeline does not
  # carry for this role, runs the role's unnamed pass (`Pipeline.first_pass/1`).
  defp pass(args, role) do
    named = Enum.find(Lagrange.Engine.Pass.values(), &(to_string(&1) == to_string(args["pass"])))

    retired =
      Enum.find(Map.keys(Pipelines.retired()), &(to_string(&1) == to_string(args["role"])))

    if named && Pipeline.stage_for(role, named),
      do: named,
      else: Pipeline.first_pass(retired || role)
  end

  # ⚠️ Matched against the enum's values, not `String.to_existing_atom/1`,
  # which raises on an unknown atom: under Oban, a retry loop that never ends.
  #
  # ⚠️ An unknown or missing role ends the run, not only the job:
  # a cancelled job leaves the run `running` forever. The cause is
  # `:unexpected_fault`, since no code here enqueues a role outside the enum.
  defp role(%{"role" => role}, run, scope) when is_binary(role) do
    case Enum.find(Lagrange.Engine.Role.values(), &(to_string(&1) == role)) do
      nil -> refuse_role(run, scope, {:unknown_role, role})
      found -> {:ok, Lagrange.Engine.Role.current(found)}
    end
  end

  # ⚠️ An atom is graded against the enum too: an unknown one reaches
  # `implemented_role/3`, whose `failed_stage` write is refused, and the run
  # stays `running`.
  defp role(%{"role" => role}, run, scope) when is_atom(role) and not is_nil(role) do
    if role in Lagrange.Engine.Role.values(),
      do: {:ok, Lagrange.Engine.Role.current(role)},
      else: refuse_role(run, scope, {:unknown_role, role})
  end

  defp role(_args, run, scope), do: refuse_role(run, scope, :role_missing)

  defp refuse_role(run, scope, reason) do
    # ⚠️ `failed_stage` is stated: a run that never started a stage has no
    # `current_stage`, and a nil write is refused. The bad role is not an enum
    # value, so the column gets where the run had got to.
    _ =
      Engine.fail_run(
        run,
        :unexpected_fault,
        %{failed_stage: run.current_stage || run.starting_stage},
        scope: scope
      )

    {:cancel, reason}
  end

  defp run_id(%Run{id: id}), do: id
  defp run_id(id) when is_binary(id), do: id
end
