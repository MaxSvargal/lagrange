defmodule Lagrange.Engine.StageRunner do
  @moduledoc """
  Where a stage runs: under its pipeline's stage supervisor on the node, never
  inside the job that started it.

  - **The cap.** Each pipeline's supervisor is started with `max_children:` its
    `stage_cap` (`agents/FR-397`; the build pipeline's is `concurrency`) and
    refuses the child past it atomically; `start/1` answers
    `{:error, :at_capacity}` and the start job waits.
  - **The holder.** `holder/0` is `"node()/boot id"`, so a restarted node never
    takes its predecessor's leases for its own.
  - **The Registry.** A running stage's waiter registers its run id in
    `Lagrange.Engine.StageRunner.Registry`; the lease keeper renews exactly those,
    so a stage whose process died stops being renewed.
  - **The lease.** A stage runs only under its run's live lease, on one node at a
    time. The waiter gives it back when the stage settles; a stage whose node
    stopped keeps it until it lapses, and the sweep resumes it.

  Only the waiter counts against the cap; the role's process runs under the
  uncapped `Lagrange.Engine.RoleSupervisor`.

  ## Configuration

  `config :lagrange_engine, Lagrange.Engine.StageRunner`:

  - `concurrency`: the node's stage cap (default 4);
  - `lease_ms`: how long a lease lives unrenewed (default 90_000);
  - `renew_ms`: how often the keeper renews (default 30_000); `:infinity`
    renews only when asked, as in a suite, where the node's keeper holds no
    sandbox connection of a test;
  - `resume_allowance`: how many times a lapsed stage is resumed before its
    run is stranded (default 2);
  - `await_ms`: how long a start job waits on a silent stage before leaving it
    to settle itself (default 0). 0 in production; tests use it to settle
    quick stages in the job.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Pipelines

  @registry Lagrange.Engine.StageRunner.Registry
  @defaults [concurrency: 4, renew_ms: 30_000, await_ms: 0]

  @doc "The Registry a running stage's waiter registers its run id in."
  @spec registry() :: module()
  def registry, do: @registry

  @doc """
  The stage supervisors: one `Task.Supervisor` per pipeline, each capped at
  its pipeline's `stage_cap` (`agents/FR-397`), so one pipeline's stages never
  take another's slots.

  `pipelines:` maps a pipeline to its cap (default: every registered
  pipeline's declared cap); `name:` names the runner. The default pipeline's
  supervisor under the default runner is `Lagrange.Engine.StageSupervisor`.

  `concurrency:` alone gives that one supervisor at that cap. Raises on a cap
  that is not a positive integer: a node that can run no stage, or any number
  of them, must not boot.
  """
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    case Keyword.fetch(opts, :concurrency) do
      {:ok, concurrency} -> supervisor_spec(Lagrange.Engine.StageSupervisor, concurrency)
      :error -> runner_spec(opts)
    end
  end

  defp runner_spec(opts) do
    name = Keyword.get(opts, :name, __MODULE__)

    caps =
      Keyword.get_lazy(opts, :pipelines, fn ->
        Map.new(Pipelines.names(), &{&1, Pipelines.capacity(&1).stage_cap})
      end)

    children = for {pipeline, cap} <- caps, do: supervisor_spec(supervisor(name, pipeline), cap)

    %{
      id: name,
      type: :supervisor,
      start: {Supervisor, :start_link, [children, [strategy: :one_for_one, name: name]]}
    }
  end

  defp supervisor_spec(name, cap) do
    if !(is_integer(cap) and cap > 0) do
      raise ArgumentError,
            "config :lagrange_engine, Lagrange.Engine.StageRunner, concurrency: must be a positive " <>
              "integer, got #{inspect(cap)}"
    end

    Supervisor.child_spec({Task.Supervisor, name: name, max_children: cap}, id: name)
  end

  @doc "The `Task.Supervisor` that runs `pipeline`'s stages under runner `name`."
  @spec supervisor(atom(), atom() | nil) :: atom()
  def supervisor(name \\ __MODULE__, pipeline)

  def supervisor(__MODULE__, pipeline) do
    name = Pipelines.name(pipeline)

    if name == Pipelines.default(),
      do: Lagrange.Engine.StageSupervisor,
      else: Module.concat(Lagrange.Engine.StageSupervisor, Macro.camelize(to_string(name)))
  end

  def supervisor(name, pipeline), do: :"#{name}.#{pipeline}"

  @doc """
  Starts `fun` under `pipeline`'s stage supervisor of runner `name`.
  `{:wait, :at_capacity}` when the pipeline already runs its cap: the stage
  waits, it is never refused.
  """
  @spec start_stage(atom(), atom(), (-> term())) ::
          {:ok, pid()} | {:wait, :at_capacity} | {:error, term()}
  def start_stage(name, pipeline, fun) when is_function(fun, 0) do
    case Task.Supervisor.start_child(supervisor(name, pipeline), fun) do
      {:ok, pid} -> {:ok, pid}
      {:error, :max_children} -> {:wait, :at_capacity}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "How many of `pipeline`'s stages runner `name` runs now."
  @spec running(atom(), atom()) :: non_neg_integer()
  def running(name, pipeline),
    do: name |> supervisor(pipeline) |> Task.Supervisor.children() |> length()

  @doc "This node's lease holder: `node()` plus this boot's id."
  @spec holder() :: String.t()
  def holder do
    case :persistent_term.get({__MODULE__, :holder}, nil) do
      nil ->
        holder = "#{node()}/#{Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)}"
        :persistent_term.put({__MODULE__, :holder}, holder)
        holder

      holder ->
        holder
    end
  end

  @doc "Whether another node holds `run_id`'s stage lease now."
  @spec leased_elsewhere?(Ecto.UUID.t()) :: boolean()
  def leased_elsewhere?(run_id),
    do: Lagrange.Engine.StageLease.held_by_others([run_id], holder()) != []

  @doc """
  Starts `fun` as a stage's waiter under `Lagrange.Engine.StageSupervisor`.
  `{:error, :at_capacity}` when the node already runs its cap.
  """
  @spec start((-> term())) :: {:ok, pid()} | {:error, :at_capacity | term()}
  def start(fun) when is_function(fun, 0) do
    case Task.Supervisor.start_child(Lagrange.Engine.StageSupervisor, fun) do
      {:ok, pid} -> {:ok, pid}
      {:error, :max_children} -> {:error, :at_capacity}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Runs `context`'s stage under the cap and the lease, from its start job.

  1. Takes the run's lease. A live lease another holder has answers
     `{:snooze, 1}`, so a hand-off that raced a release is not lost.
  2. Starts the stage's waiter. A full node gives the lease back and answers
     `{:snooze, 5}`: the stage waits, it never fails.
  3. Waits while the stage works, and at most `await_ms` of an invocation's
     silence. A stage that ends inside that is settled by the job; one still
     running is left to its waiter, and the job returns `:ok`.

  A stage already finished and handed off ends the job before any lease, so a
  second start job for it is a no-op.

  A waiter left alone gives the lease back and, in the same transaction, inserts
  an `Lagrange.Engine.Workers.SettleStageWorker` job with the stage's answer. A
  compare-and-swap between job and waiter decides who settles, exactly once.

  `start` is what a settle job needs to restart the stage: role, attempt,
  input, tries spent and `max_attempts`.
  """
  @spec run(Lagrange.Engine.Roles.Context.t(), atom(), map()) :: term()
  def run(context, disposition, start) do
    if handed_off?(context) do
      :ok
    else
      run_id = context.run.id
      holder = holder()

      case Lagrange.Engine.StageLease.take(run_id, holder) do
        :ok -> launch(context, disposition, start, holder)
        {:error, :held} -> {:snooze, 1}
      end
    end
  end

  defp handed_off?(%{stage: %{finished_at: %DateTime{}}} = context),
    do: Lagrange.Engine.StageSettlement.handed_off?(context)

  defp handed_off?(_context), do: false

  # 0: undecided; 1: the job settles; 2: the waiter settles.
  @undecided 0
  @job_settles 1
  @waiter_settles 2

  defp launch(context, disposition, start, holder) do
    owner = self()
    ref = make_ref()
    decided = :atomics.new(1, signed: false)
    run_id = context.run.id

    waiter = fn ->
      waiter(context, disposition, start, holder, {owner, ref, decided})
    end

    case start_waiter(Pipelines.name(context.run), waiter) do
      {:ok, pid} ->
        await(pid, ref, decided, run_id, holder)

      {:error, :at_capacity} ->
        Lagrange.Engine.StageLease.release(run_id, holder)
        {:snooze, 5}

      {:error, reason} ->
        Lagrange.Engine.StageLease.release(run_id, holder)
        {:error, reason}
    end
  end

  defp start_waiter(pipeline, fun) do
    case Lagrange.Tracing.start_child(supervisor(pipeline), fun) do
      {:ok, pid} -> {:ok, pid}
      {:error, :max_children} -> {:error, :at_capacity}
      {:error, reason} -> {:error, reason}
    end
  end

  defp waiter(context, disposition, start, holder, {owner, ref, decided}) do
    run_id = context.run.id
    :ok = claim(run_id)
    started = Lagrange.Engine.Clock.monotonic_time(:millisecond)
    result = execute(context, disposition)

    case :atomics.compare_exchange(decided, 1, @undecided, @job_settles) do
      :ok ->
        send(owner, {ref, result})

      _waiter_settles ->
        settle_detached(run_id, holder, start, summary(result, started))
    end
  end

  # A crash in the stage is an answer like any other: the settle job retries
  # it, as the start job's own crash would have been.
  defp execute(context, disposition) do
    Lagrange.Engine.StageExecution.execute(context, disposition)
  rescue
    exception -> {:error, {:crashed, Exception.message(exception)}}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  # ⚠️ One transaction: a lease given back with no settle job would leave a
  # run with an open stage nobody runs and no lease to lapse, which no sweep
  # finds.
  defp settle_detached(run_id, holder, start, summary) do
    Lagrange.Resource.repo().transaction(fn ->
      :ok = Lagrange.Engine.StageLease.release(run_id, holder)

      {:ok, _job} =
        %{"run_id" => run_id, "start" => start, "summary" => summary}
        |> Lagrange.Engine.Workers.SettleStageWorker.new()
        |> Lagrange.Tracing.insert_job()
    end)
  end

  defp summary(result, started) do
    base = %{"elapsed_ms" => Lagrange.Engine.Clock.monotonic_time(:millisecond) - started}

    case result do
      {:snooze, seconds} ->
        Map.merge(base, %{"outcome" => "snooze", "seconds" => seconds})

      {:cancel, reason} ->
        Map.merge(base, %{
          "outcome" => "cancel",
          "reason" => inspect(reason),
          "quiet" => Lagrange.Engine.Workers.StageWorker.quiet_cancel?(reason)
        })

      {:error, reason} ->
        Map.merge(base, %{"outcome" => "error", "reason" => inspect(reason)})

      _ok ->
        Map.put(base, "outcome", "ok")
    end
  end

  defp await(pid, ref, decided, run_id, holder) do
    monitor = Process.monitor(pid)
    await_ms = config(:await_ms)
    since = Lagrange.Engine.Clock.monotonic_time(:millisecond)

    if await_ms <= 0 do
      detach_or_wait(pid, monitor, ref, decided, run_id, holder, since, await_ms)
    else
      wait(pid, monitor, ref, decided, run_id, holder, since, await_ms)
    end
  end

  defp wait(pid, monitor, ref, decided, run_id, holder, since, await_ms) do
    receive do
      {^ref, result} ->
        receive do
          {:DOWN, ^monitor, :process, ^pid, _reason} -> :ok
        end

        Lagrange.Engine.StageLease.release(run_id, holder)
        result

      {:DOWN, ^monitor, :process, ^pid, reason} ->
        # Died before it answered, and before anyone was chosen to settle:
        # the job settles, with the death as the answer.
        Lagrange.Engine.StageLease.release(run_id, holder)
        {:error, {:stage_exited, reason}}
    after
      min(100, await_ms) ->
        if silent_for(run_id, since) >= await_ms,
          do: detach_or_wait(pid, monitor, ref, decided, run_id, holder, since, await_ms),
          else: wait(pid, monitor, ref, decided, run_id, holder, since, await_ms)
    end
  end

  # The waiter may have answered in the same instant; then the answer is in
  # the mailbox, and it is the job's to settle.
  defp detach_or_wait(pid, monitor, ref, decided, run_id, holder, since, await_ms) do
    case :atomics.compare_exchange(decided, 1, @undecided, @waiter_settles) do
      :ok ->
        Process.demonitor(monitor, [:flush])
        :ok

      _job_settles ->
        wait(pid, monitor, ref, decided, run_id, holder, since, max(await_ms, 1))
    end
  end

  # Silence is an invocation's: from its registration or its last output.
  # Between invocations the stage does its own work, which a loaded host can
  # make slow, and leaving on that would be leaving for no reason.
  defp silent_for(run_id, since) do
    case Lagrange.Engine.Runtime.last_output_at(run_id) do
      {:ok, at} -> Lagrange.Engine.Clock.monotonic_time(:millisecond) - max(at, since)
      :none -> 0
    end
  end

  @doc """
  Registers the calling process as the waiter of `run_id`'s stage, stopping
  an earlier waiter of the same run on this node first.
  """
  # ⚠️ An earlier waiter here means its lease lapsed while it ran (the keeper
  # could not renew) and this take resumed the stage under the same holder.
  # The newer take wins, as the keeper's guard decides across nodes.
  @spec claim(Ecto.UUID.t(), module()) :: :ok
  def claim(run_id, registry \\ @registry) do
    case Registry.register(registry, run_id, nil) do
      {:ok, _owner} ->
        :ok

      {:error, {:already_registered, earlier}} ->
        monitor = Process.monitor(earlier)
        stop(run_id, registry)

        receive do
          {:DOWN, ^monitor, :process, ^earlier, _reason} -> :ok
        end

        claim(run_id, registry)
    end
  end

  @doc false
  @spec running(module()) :: [Ecto.UUID.t()]
  def running(registry \\ @registry),
    do: Registry.select(registry, [{{:"$1", :_, :_}, [], [:"$1"]}])

  @doc """
  Stops the stage of `run_id` running on this node: its waiter, and the
  invocation the role is making, through the run's stop.
  The role's own process ends when its invocation does.
  """
  @spec stop(Ecto.UUID.t(), module()) :: :ok
  def stop(run_id, registry \\ @registry) do
    for {pid, _value} <- Registry.lookup(registry, run_id), do: Process.exit(pid, :kill)
    Lagrange.Engine.Runtime.stop(run_id)
  end

  @doc """
  Every process running a stage on this node: the waiters under each
  pipeline's stage supervisor and the role processes (and their stop
  watchers) under `Lagrange.Engine.RoleSupervisor`.
  """
  @spec processes() :: [pid()]
  def processes do
    Enum.flat_map(Pipelines.names(), &Task.Supervisor.children(supervisor(&1))) ++
      Task.Supervisor.children(Lagrange.Engine.RoleSupervisor)
  end

  @doc "A value from `config :lagrange_engine, Lagrange.Engine.StageRunner`, or its default."
  @spec config(atom()) :: term()
  def config(key) do
    :lagrange_engine
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get_lazy(key, fn -> Keyword.fetch!(@defaults, key) end)
  end
end
