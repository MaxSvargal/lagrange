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

  @type summary :: %{probed: non_neg_integer(), recovered: non_neg_integer()}

  @doc """
  Probes every row recorded `running` or `starting`, and every row recorded
  `stopped` for an `:always_running` environment, and queues a repair for each
  one whose compute is lost. Returns how many were probed and recovered.

  Options: `:max_concurrency` (default #{@max_concurrency}) and
  `:probe_timeout_ms` (default #{@probe_timeout_ms}).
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

    recovered =
      records
      |> probe(opts)
      |> Enum.count(fn {record, status} -> recover(record, status) end)

    Logger.info("boot recovery: probed #{length(records)} sandbox(es), recovered #{recovered}")
    %{probed: length(records), recovered: recovered}
  rescue
    error ->
      Logger.error("boot recovery: stopped early: #{Exception.message(error)}")
      %{probed: 0, recovered: 0}
  end

  @doc "`run/1` on each gateway `hello`, the gateway client's `:on_hello`."
  @spec on_hello(map()) :: summary()
  def on_hello(_hello), do: run()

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

  defp recover(record, status) when status in @lost do
    with {:ok, _starting} <- mark_starting(record),
         :ok <- EdgePush.push(record.environment_ref),
         {:ok, _job} <-
           ColdStartWorker.request(record.environment_ref, priority: 3, owed: true, pin: true) do
      Logger.warning(
        "boot recovery: sandbox #{record.id} (environment #{record.environment_ref}) " <>
          "read #{record.state} but the mechanism reports #{status}; a repair is queued"
      )

      true
    else
      {:error, reason} ->
        Logger.error("boot recovery: sandbox #{record.id} was not recovered: #{inspect(reason)}")
        false
    end
  end

  defp recover(record, {:error, reason}) do
    Logger.warning(
      "boot recovery: sandbox #{record.id} left as it reads (#{record.state}): " <>
        "its mechanism did not answer (#{inspect(reason)})"
    )

    false
  end

  defp recover(_record, _serving_or_unknown), do: false

  # A row already `starting` stays as it is: the route source emits nothing for
  # it, and writing it again would only move `updated_at`.
  defp mark_starting(%{state: :starting} = record), do: {:ok, record}

  defp mark_starting(record),
    do: Ash.update(record, %{}, action: :mark_starting, authorize?: false)
end
