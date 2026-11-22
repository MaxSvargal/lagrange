defmodule Lagrange.Hosting.BootRecovery do
  @moduledoc """
  Brings back, at boot, every sandbox whose row says it is serving and whose
  compute is gone.

  ## Why a row that reads `running` is not believed

  A row is what the platform last wrote, not what is true now.
  `ExSandbox.Mechanism.Beam` keeps its sandboxes in the node's own memory, so
  a platform restart takes every one of them down and leaves every row reading
  `running` at a port nothing listens on. `Lagrange.Hosting.Routing.RouteSource` routes
  from the row, so without this pass the edge keeps dialing those ports and
  every published application answers 502 until an operator steps in.

  So this asks each mechanism, once, what it is actually doing.

  ## What it does with the answer

  | reported | done |
  |---|---|
  | `:stopped`, `:provisioned`, `:absent` | lost: `mark_starting`, withdraw the edge route, queue a cold start |
  | `:running`, `:starting`, `:stopping` | nothing: it is serving, or on its way |
  | `:unknown`, an error, no answer in time | nothing: no repair it cannot reason about |

  Before that, whatever a mechanism runs that no live record claims is
  stopped (`Lagrange.Hosting.Reconcile.stop_unclaimed/1`, `sandbox/FR-295`),
  and a `failed` row whose start a host capability refused, recorded under
  the tenant's cause by an older release, is refiled under the host's
  (`ColdStartWorker.refile_host_refusals/0`, `sandbox/FR-302`), so a repair
  pass starts it again.

  ⚠️ `mark_starting` first, before anything else: while the row reads
  `running`, the route source hands the edge the dead port.

  `starting` is true, since a start is now owed, and the product's cold-start plug
  reads a `starting` row over lost compute as drift and joins the same job.
  `mark_stopped` would read on an `:always_running` environment as "stopped by
  the platform" and answer the fault page instead.

  ## The repair is the cold-start job's, not this module's

  `Lagrange.Hosting.Workers.ColdStartWorker` runs `repair_sandbox/2`, the same
  ladder a visitor's request would. Its job is unique per environment, so a
  visitor who arrives during recovery joins the repair instead of racing it,
  and the `hosting_cold_start` queue bounds how many repairs run at once. The
  job then pushes the new address to the edge.

  ## Repairs go out in batches

  Every lost row is marked `starting` at once; the owed starts are queued
  `:batch` at a time (default 3), each batch after the previous one has left
  `starting` or `:batch_timeout_ms` (default 120 s) has passed
  (`deployment/FR-344`), both set under
  `config :lagrange_hosting, Lagrange.Hosting.BootRecovery`. A start that
  fails to queue is retried with the next batch; one still unqueued at the
  end, or when a batch raises, is marked `failed` for the host-failure
  relaunch and named in the log. Each batch emits
  `[:lagrange, :hosting, :boot_recovery, :batch]` with its `:index`, `:of`
  and `:environments`, measuring `:queued` and `:waited_ms`, the wait on the
  batch before it. One pass runs at a time: a `hello` during a pass runs
  one more pass after it.

  ## Never blocks a boot

  Run from a temporary task after Oban (`Lagrange.Hosting.Extension`). Each probe is
  bounded in time and count, and any failure is logged and dropped: a node
  that could not recover its sandboxes still boots and still answers.
  """

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Beam.Eviction
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Routing.EdgePush
  alias Lagrange.Hosting.Interface
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.ColdStartWorker

  @lost [:stopped, :provisioned, :absent]
  @max_concurrency 8
  @probe_timeout_ms 10_000
  @batch 3
  @batch_timeout_ms 120_000
  @batch_poll_ms 2_000

  @type summary :: %{probed: non_neg_integer(), recovered: non_neg_integer()}

  @doc """
  Probes every row recorded `running` or `starting`, and every row recorded
  `stopped` for an `:always_running` environment, and queues a repair for each
  one whose compute is lost. Returns how many were probed and recovered.

  Options: `:max_concurrency` (default #{@max_concurrency}),
  `:probe_timeout_ms` (default #{@probe_timeout_ms}), `:batch` and
  `:batch_timeout_ms`, which default to the application config, and
  `:request`, the 2-arity function that queues a start (default
  `ColdStartWorker.request/2`).
  """
  @spec run(keyword()) :: summary()
  def run(opts \\ []) do
    :ok = Lagrange.Hosting.Beam.Placements.register_local()
    stopped = Lagrange.Hosting.Reconcile.stop_unclaimed()
    if stopped > 0, do: Logger.warning("boot recovery: stopped #{stopped} unclaimed sandbox(es)")
    refiled = ColdStartWorker.refile_host_refusals()

    if refiled > 0,
      do: Logger.warning("boot recovery: refiled #{refiled} host capability refusal(s)")

    records = serving()

    opts = Keyword.merge(config(), opts)

    recovered =
      records
      |> probe(opts)
      |> Enum.filter(fn {record, status} -> lost(record, status) end)
      |> Enum.map(fn {record, _status} -> record end)
      |> queue_in_batches(opts)

    Logger.info("boot recovery: probed #{length(records)} sandbox(es), recovered #{recovered}")
    %{probed: length(records), recovered: recovered}
  rescue
    error ->
      Logger.error("boot recovery: stopped early: #{Exception.message(error)}")
      %{probed: 0, recovered: 0}
  end

  @doc """
  `run/1` on each gateway `hello`, the gateway client's `:on_hello`, which the
  client runs in its own task. A `hello` during a pass asks that pass for one
  more run and returns at once.
  """
  @spec on_hello(map(), keyword()) :: summary() | :queued
  def on_hello(_hello, opts \\ []) do
    if claim() do
      try do
        passes(opts)
      after
        Process.unregister(__MODULE__)
      end
    else
      if pass = Process.whereis(__MODULE__), do: send(pass, :again)
      Logger.info("boot recovery: a pass is running; it runs once more after it")
      :queued
    end
  end

  defp claim do
    Process.register(self(), __MODULE__)
  rescue
    ArgumentError -> false
  end

  defp passes(opts) do
    summary = run(opts)

    receive do
      :again -> flush_again() && passes(opts)
    after
      0 -> summary
    end
  end

  defp flush_again do
    receive do
      :again -> flush_again()
    after
      0 -> true
    end
  end

  defp serving do
    SandboxRecord
    |> Ash.Query.filter(state in [:running, :starting] and not is_nil(mechanism))
    |> Ash.read!(authorize?: false)
    |> Enum.concat(kept_up_but_stopped())
  end

  # ⚠️ An `:always_running` environment owes a running sandbox whatever its row
  # reads. Nothing else starts one recorded `stopped`: `Reconcile` leaves a
  # stop alone and the relaunch takes only `failed` rows. One stopped by
  # pressure eviction stays stopped until its next request wakes it
  # (`sandbox/FR-329`).
  defp kept_up_but_stopped do
    stopped =
      SandboxRecord
      |> Ash.Query.filter(state == :stopped and not is_nil(mechanism))
      |> Ash.read!(authorize?: false)

    refs = Enum.map(stopped, & &1.environment_ref)

    kept_up =
      Environment
      |> Ash.Query.filter(id in ^refs and availability_mode == :always_running)
      |> Ash.Query.select([:id])
      |> Ash.read!(authorize?: false)
      |> MapSet.new(& &1.id)

    owed = Enum.filter(stopped, &MapSet.member?(kept_up, &1.environment_ref))
    evicted = owed |> Enum.map(& &1.id) |> Eviction.evicted()

    Enum.reject(owed, &MapSet.member?(evicted, &1.id))
  end

  defp probe(records, opts) do
    records
    |> Task.async_stream(&Interface.sandbox_status/1,
      max_concurrency: Keyword.get(opts, :max_concurrency, @max_concurrency),
      timeout: Keyword.get(opts, :probe_timeout_ms, @probe_timeout_ms),
      on_timeout: :kill_task,
      ordered: true
    )
    |> Enum.zip(records)
    |> Enum.map(fn
      {{:ok, {:ok, status}}, record} -> {record, status}
      {{:ok, {:error, reason}}, record} -> {record, {:error, reason}}
      {{:exit, reason}, record} -> {record, {:error, {:probe_exited, reason}}}
    end)
  end

  defp lost(record, status) when status in @lost do
    case mark_starting(record) do
      {:ok, _starting} ->
        Logger.warning(
          "boot recovery: sandbox #{record.id} (environment #{record.environment_ref}) " <>
            "read #{record.state} but the mechanism reports #{status}; a repair is owed"
        )

        withdraw(record)
        true

      {:error, reason} ->
        Logger.error("boot recovery: sandbox #{record.id} was not recovered: #{inspect(reason)}")
        false
    end
  end

  defp lost(record, {:error, reason}) do
    Logger.warning(
      "boot recovery: sandbox #{record.id} left as it reads (#{record.state}): " <>
        "its mechanism did not answer (#{inspect(reason)})"
    )

    false
  end

  defp lost(_record, _serving_or_unknown), do: false

  defp withdraw(record) do
    EdgePush.push(record.environment_ref)
  rescue
    error ->
      Logger.error(
        "boot recovery: route of #{record.id} not withdrawn: #{Exception.message(error)}"
      )
  end

  defp queue_in_batches(records, opts) do
    batches = Enum.chunk_every(records, max(Keyword.get(opts, :batch, @batch), 1))
    send_batches(batches, {1, length(batches)}, [], {0, 0}, opts)
  end

  defp send_batches([], _index, retry, {queued, _waited}, opts),
    do: queued + settle(retry, opts)

  defp send_batches([batch | rest], {index, count}, retry, {queued, waited}, opts) do
    {sent, failed} = Enum.split_with(retry ++ batch, &queue(&1, opts))
    queued = queued + length(sent)
    Logger.info("boot recovery: batch #{index} of #{count} queued #{length(sent)} repair(s)")

    :telemetry.execute(
      [:lagrange, :hosting, :boot_recovery, :batch],
      %{queued: length(sent), waited_ms: waited},
      %{index: index, of: count, environments: Enum.map(sent, & &1.environment_ref)}
    )

    started = System.monotonic_time(:millisecond)

    if rest == [] or awaited?(sent, index, opts) do
      waited = System.monotonic_time(:millisecond) - started
      send_batches(rest, {index + 1, count}, failed, {queued, waited}, opts)
    else
      queued + settle(failed ++ Enum.concat(rest), opts)
    end
  end

  defp awaited?(sent, index, opts) do
    await_batch(sent, opts)
    true
  rescue
    error ->
      Logger.error("boot recovery: waiting on batch #{index} failed: #{Exception.message(error)}")
      false
  end

  defp settle([], _opts), do: 0

  defp settle(records, opts) do
    {sent, unsent} = Enum.split_with(records, &queue(&1, opts))

    if unsent != [] do
      Enum.each(unsent, &mark_failed/1)

      Logger.error(
        "boot recovery: #{length(unsent)} repair(s) were not queued and are marked failed " <>
          "for the host-failure relaunch: #{Enum.map_join(unsent, ", ", & &1.id)}"
      )
    end

    length(sent)
  end

  defp queue(record, opts) do
    request = Keyword.get(opts, :request, &ColdStartWorker.request/2)

    case request.(record.environment_ref, priority: 3, owed: true, pin: true) do
      {:ok, _job} ->
        true

      {:error, reason} ->
        Logger.error("boot recovery: sandbox #{record.id} was not queued: #{inspect(reason)}")
        false
    end
  rescue
    error ->
      Logger.error(
        "boot recovery: sandbox #{record.id} was not queued: #{Exception.message(error)}"
      )

      false
  end

  defp mark_failed(record) do
    with {:error, reason} <- mark_failed_action(record) do
      Logger.error("boot recovery: sandbox #{record.id} is left starting: #{inspect(reason)}")
    end
  end

  defp mark_failed_action(record) do
    Ash.update(
      record,
      %{reason: :mechanism_error, detail: "boot recovery could not queue its repair"},
      action: :mark_failed,
      authorize?: false
    )
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp await_batch(records, opts) do
    deadline =
      System.monotonic_time(:millisecond) +
        Keyword.get(opts, :batch_timeout_ms, @batch_timeout_ms)

    await_batch(Enum.map(records, & &1.id), deadline, opts)
  end

  defp await_batch([], _deadline, _opts), do: :ok

  defp await_batch(ids, deadline, opts) do
    starting =
      SandboxRecord
      |> Ash.Query.filter(id in ^ids and state == :starting)
      |> Ash.Query.select([:id])
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.id)

    cond do
      starting == [] ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        Logger.warning(
          "boot recovery: #{length(starting)} start(s) still owed; the next batch goes"
        )

      true ->
        Process.sleep(Keyword.get(opts, :batch_poll_ms, @batch_poll_ms))
        await_batch(starting, deadline, opts)
    end
  end

  defp config, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])

  # A row already `starting` stays as it is: the route source emits nothing for
  # it, and writing it again would only move `updated_at`.
  defp mark_starting(%{state: :starting} = record), do: {:ok, record}

  defp mark_starting(record),
    do: Ash.update(record, %{}, action: :mark_starting, authorize?: false)
end
