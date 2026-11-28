defmodule Lagrange.Hosting.Beam.Eviction do
  @moduledoc """
  Makes room on a gateway for a start or a build by stopping idle sandboxes
  (`sandbox/FR-325`, `sandbox/FR-329`).

  Candidates, in order, each one stopped and the room checked again before
  the next:

  1. running `:on_demand` sandboxes of any owner, least recently visited first;
  2. while the gateway's production eviction is on, running `:always_running`
     sandboxes, the lowest plan first (`Lagrange.Tenancy.Plans.keys/0`) and
     within a plan the least recently visited first.

  A candidate served no request and changed no state within its idle window
  (`:evict_idle_ms`, `:evict_production_idle_ms`), and never within the floor
  (`:evict_floor_ms`, 5 minutes) whatever the window; one never visited counts
  as the oldest. Nothing is stopped while the request-activity signal is stale
  (`IdleSandboxSweepWorker.activity_signal/0`), and the sandbox being placed is
  never a candidate.

  A gateway's `evict_production` decides for it; `nil` takes
  `config :lagrange_hosting, evict_production_under_pressure:` (true unless
  set). Each stop is `Lifecycle.stop_sandbox/2` with `reason: :evicted`, whose
  operation record names the freed memory and starts with `evicted_detail/0`.
  An evicted sandbox wakes on its next request through the cold-start path,
  or once a gateway has room for it again (`rewarm/0`, `sandbox/FR-336`);
  boot recovery leaves it stopped (`evicted/1`).
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Lifecycle
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Hosting.Workers.IdleSandboxSweepWorker
  alias Lagrange.Tenancy.Plans
  alias Lagrange.Tenancy.Tenant

  @evicted_detail "evicted"
  @idle_ms :timer.minutes(10)
  @production_idle_ms :timer.hours(24)
  @floor_ms :timer.minutes(5)
  @rewarm_spare_mb 1024
  @rewarm_visited_within_ms :timer.hours(24)

  @type evicted :: %{sandbox_id: String.t(), environment_ref: String.t(), freed_mb: integer()}

  @doc "The prefix of an eviction's operation-record detail."
  @spec evicted_detail() :: String.t()
  def evicted_detail, do: @evicted_detail

  @doc """
  Stops candidates on gateways in `scope` (`:any`, `:local` or `:remote`) until one has
  room for `memory_mb`, never `keep`. Answers what it stopped, `[]` when there
  was room already or nothing to stop.
  """
  @spec make_room(non_neg_integer(), :any | :local | :remote, String.t()) :: [evicted()]
  def make_room(memory_mb, scope, keep) do
    if fits?(memory_mb, scope) or IdleSandboxSweepWorker.activity_signal() != :fresh do
      []
    else
      memory_mb |> evict(candidates(scope, keep), keep, []) |> Enum.reverse()
    end
  end

  @doc "Whether production eviction is on for `gateway`."
  @spec production?(Gateway.t()) :: boolean()
  def production?(%Gateway{evict_production: nil}),
    do: Lagrange.Config.get_env(:lagrange_hosting, :evict_production_under_pressure, true)

  def production?(%Gateway{evict_production: on?}), do: on?

  @doc """
  The ids among `sandbox_ids` whose latest stop was an eviction. Boot recovery
  leaves these stopped; their next visitor wakes them.
  """
  @spec evicted([String.t()]) :: MapSet.t(String.t())
  def evicted([]), do: MapSet.new()

  # The latest stop is the one no later stop of the same sandbox follows; an
  # eviction condition beside `distinct` would apply first and keep the latest
  # eviction instead.
  def evicted(sandbox_ids) do
    evicted_prefix = @evicted_detail <> "%"

    OperationRecord
    |> Ash.Query.filter(
      sandbox_ref in ^sandbox_ids and action == :stop and
        like(failure_detail, ^evicted_prefix) and
        not exists(
          OperationRecord,
          sandbox_ref == parent(sandbox_ref) and action == :stop and
            occurred_at > parent(occurred_at)
        )
    )
    |> Ash.Query.select([:sandbox_ref])
    |> Ash.read!(authorize?: false)
    |> MapSet.new(& &1.sandbox_ref)
  end

  @doc """
  Queues an owed start for each evicted always-running sandbox a gateway has
  room for, the highest plan first and the most recently visited first within
  a plan, counting the room the earlier ones take (`sandbox/FR-336`), and
  leaving `:rewarm_spare_mb` free for a start someone is waiting on. Only a
  sandbox with a request within `:rewarm_visited_within_ms` (24 hours; `0`
  takes every one) is queued; any other waits for its next request
  (`sandbox/FR-347`). Answers the environment ids it queued.
  """
  @spec rewarm() :: [String.t()]
  def rewarm do
    stopped =
      SandboxRecord
      |> Ash.Query.filter(state == :stopped and not is_nil(mechanism))
      |> Ash.read!(authorize?: false)

    modes = modes(Enum.map(stopped, & &1.environment_ref))
    kept_up = Enum.filter(stopped, &(modes[&1.environment_ref] == :always_running))
    evicted = kept_up |> Enum.map(& &1.id) |> evicted()
    plans = plans(Enum.map(kept_up, & &1.owner_ref))

    kept_up
    |> Enum.filter(&(MapSet.member?(evicted, &1.id) and visited_lately?(&1)))
    |> Enum.sort_by(&{-rank(plans[&1.owner_ref]), -visited(&1)})
    |> Enum.reduce({0, []}, fn record, {reserved, queued} ->
      needed = reserved + (record.memory_limit_mb || 0)

      with true <- Placements.room_for?(needed + rewarm_spare_mb()),
           {:ok, _job} <-
             ColdStartWorker.request(record.environment_ref, owed: true, priority: 3) do
        Logger.info("hosting: re-warming evicted sandbox #{record.id}")
        {needed, [record.environment_ref | queued]}
      else
        _no_room -> {reserved, queued}
      end
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  defp evict(_memory_mb, [], _keep, stopped), do: stopped

  defp evict(memory_mb, [candidate | rest], keep, stopped) do
    stopped = stop(candidate, memory_mb, keep, stopped)

    if fits?(memory_mb, candidate.scope),
      do: stopped,
      else: evict(memory_mb, rest, keep, stopped)
  end

  defp stop(candidate, memory_mb, keep, stopped) do
    detail =
      "#{@evicted_detail}: freed #{candidate.freed_mb}MB of #{candidate.kind} " <>
        "for #{keep} (#{memory_mb}MB)"

    case Lifecycle.stop_sandbox(candidate.record,
           reason: :evicted,
           operation_detail: detail
         ) do
      {:ok, _stopped} ->
        Logger.info(
          "hosting: evicted #{candidate.kind} sandbox #{candidate.record.id} " <>
            "(environment #{candidate.record.environment_ref}, last visited " <>
            "#{inspect(candidate.record.last_request_at)}), freeing #{candidate.freed_mb}MB " <>
            "for #{keep}"
        )

        [
          %{
            sandbox_id: candidate.record.id,
            environment_ref: candidate.record.environment_ref,
            freed_mb: candidate.freed_mb
          }
          | stopped
        ]

      {:error, reason} ->
        Logger.warning("hosting: eviction of #{candidate.record.id} failed: #{inspect(reason)}")

        stopped
    end
  end

  @doc "Whether a gateway in `scope` has room for `memory_mb`."
  @spec fits?(non_neg_integer(), :any | :local | :remote) :: boolean()
  def fits?(memory_mb, scope) do
    Gateway
    |> Ash.Query.for_read(:with_capacity_for, %{memory_mb: memory_mb}, authorize?: false)
    |> Placements.scoped(scope)
    |> Ash.exists?()
  end

  # Bounded by the sandboxes placed on the fleet's gateways, a few dozen.
  defp candidates(scope, keep) do
    placements =
      Placement
      |> Ash.Query.filter(active == true and sandbox_id != ^keep)
      |> placed_in(scope)
      |> Ash.Query.load(:gateway)
      |> Ash.read!(authorize?: false)

    records = idle_records(placements)
    modes = modes(Enum.map(records, & &1.environment_ref))
    plans = plans(Enum.map(records, & &1.owner_ref))
    by_id = Map.new(placements, &{&1.sandbox_id, &1})

    records
    |> Enum.flat_map(fn record ->
      placement = by_id[to_string(record.id)]

      candidate = %{
        record: record,
        scope: scope,
        freed_mb: placement.memory_mb || 0,
        plan_rank: rank(plans[record.owner_ref])
      }

      case modes[record.environment_ref] do
        :on_demand ->
          if idle_for?(record, idle_ms()), do: [Map.put(candidate, :kind, :preview)], else: []

        :always_running ->
          if production?(placement.gateway) and idle_for?(record, production_idle_ms()),
            do: [Map.put(candidate, :kind, :production)],
            else: []

        nil ->
          []
      end
    end)
    |> Enum.sort_by(&order/1)
  end

  # Every placement has its gateway (`allow_nil?: false`, restricted delete).
  defp placed_in(query, :local), do: Ash.Query.filter(query, is_nil(gateway.launch_target))
  defp placed_in(query, :remote), do: Ash.Query.filter(query, not is_nil(gateway.launch_target))
  defp placed_in(query, :any), do: query

  defp idle_records([]), do: []

  defp idle_records(placements) do
    ids = for %{sandbox_id: id} <- placements, {:ok, uuid} <- [Ecto.UUID.cast(id)], do: uuid

    SandboxRecord
    |> Ash.Query.filter(id in ^ids and state == :running)
    |> Ash.read!(authorize?: false)
  end

  defp modes(refs) do
    Environment
    |> Ash.Query.filter(id in ^Enum.uniq(refs))
    |> Ash.Query.select([:id, :availability_mode])
    |> Ash.read!(authorize?: false)
    |> Map.new(&{to_string(&1.id), &1.availability_mode})
  end

  defp plans(owner_refs) do
    ids = for ref <- Enum.uniq(owner_refs), {:ok, uuid} <- [Ecto.UUID.cast(ref)], do: uuid

    Tenant
    |> Ash.Query.filter(id in ^ids)
    |> Ash.Query.select([:id, :plan])
    |> Ash.read!(authorize?: false)
    |> Map.new(&{to_string(&1.id), &1.plan})
  end

  defp rank(plan), do: Enum.find_index(Plans.keys(), &(&1 == Plans.cast(plan))) || 0

  defp idle_for?(record, window_ms) do
    since = DateTime.add(DateTime.utc_now(), -window_ms, :millisecond)

    before?(record.last_request_at, since) and before?(record.state_changed_at, since)
  end

  defp before?(nil, _since), do: true
  defp before?(at, since), do: DateTime.before?(at, since)

  defp order(%{kind: kind, plan_rank: rank, record: record}) do
    case kind do
      :preview -> {0, 0, visited(record)}
      :production -> {1, rank, visited(record)}
    end
  end

  defp visited(%{last_request_at: nil}), do: 0
  defp visited(%{last_request_at: at}), do: DateTime.to_unix(at, :microsecond)

  defp visited_lately?(record) do
    case Keyword.get(config(), :rewarm_visited_within_ms, @rewarm_visited_within_ms) do
      0 ->
        true

      window_ms ->
        not before?(
          record.last_request_at,
          DateTime.add(DateTime.utc_now(), -window_ms, :millisecond)
        )
    end
  end

  defp rewarm_spare_mb, do: Keyword.get(config(), :rewarm_spare_mb, @rewarm_spare_mb)

  defp idle_ms, do: max(Keyword.get(config(), :evict_idle_ms, @idle_ms), floor_ms())

  defp production_idle_ms,
    do: max(Keyword.get(config(), :evict_production_idle_ms, @production_idle_ms), floor_ms())

  defp floor_ms, do: Keyword.get(config(), :evict_floor_ms, @floor_ms)

  defp config, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
end
