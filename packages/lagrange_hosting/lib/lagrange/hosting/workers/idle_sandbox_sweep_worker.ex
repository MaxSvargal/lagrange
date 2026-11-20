defmodule Lagrange.Hosting.Workers.IdleSandboxSweepWorker do
  @moduledoc """
  Stops running `:on_demand` sandboxes that have served no request for their
  environment's `idle_timeout_seconds`.

  ⚠️ This job stops paying customers' sandboxes; every judgment in it leans
  toward not stopping, and it ships disabled.

  ## The idle model

  * The clock is `hosting_records.last_request_at`, and only that.
  * Only `Lagrange.Hosting.Workers.RequestActivityScrapeWorker` resets it, from
    Caddy's per-hostname request counters.
  * A sandbox that is busy but silent reads as idle and is stopped.

  The comparison is an `Ash.Query.filter` with an `exists/2` over the
  environment, compiled to one `SELECT` with one `now()`. The
  `availability_mode = 'on_demand'` and `last_request_at IS NOT NULL` conditions
  are in the query, so `:always_running` and never-requested sandboxes are never
  selected.

  ## ⚠️ The blind-sweep guard

  An old `last_request_at` counts as idleness only if the most recent completed
  scrape exists, reported itself authoritative, and completed within **twice**
  the scrape interval, and no attempt at a scrape has failed since
  (`sandbox/FR-250`); otherwise a scrape outage would stop the whole fleet.

  The refusal logs `refusing to sweep`; a sweep that found nothing logs
  `nothing idle`. ⚠️ Keep them distinct: they mean a blind platform and a busy
  fleet.

  ## Disabled by default

  `config :lagrange_hosting, #{inspect(__MODULE__)}, enabled?: true` turns it on; until
  then `perform/1` returns `:ok` without selecting anything. It is a config key
  so it can be switched off without a release, and so the scrape can populate
  `last_request_at` for inspection before anything acts on it.

  ## ⚠️ What this cannot see

  Work that is not an HTTP request is invisible, and a sandbox doing it is
  stopped mid-flight. `Lagrange.Hosting.Lifecycle.stop_sandbox/2` keeps the data
  store and the product's cold-start plug brings the sandbox back on the next
  request; an environment that cannot lose in-flight compute is
  `:always_running`, which this never touches.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :hosting_idle, max_attempts: 3

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Lifecycle
  alias Lagrange.Hosting.Routing.SnapshotCapture
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.RequestActivityScrapeWorker

  require Ash.Query
  require Logger

  @doc """
  Whether the sweep acts. `false` unless configured otherwise -- see the
  moduledoc; this is the switch that arms the feature.
  """
  @spec enabled?() :: boolean()
  def enabled? do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:enabled?, false)
  end

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    cond do
      not enabled?() ->
        :ok

      not signal_fresh?() ->
        :ok

      true ->
        sweep()
    end
  end

  defp signal_fresh? do
    case activity_signal() do
      :fresh -> true
      {:stale, why} -> refuse(why)
    end
  end

  @doc """
  Whether the request-activity signal can vouch for idleness. Stale on every
  uncertainty, including a scrape that ran but could not vouch for its own
  answer; pressure eviction (`Lagrange.Hosting.Beam.Eviction`) stops nothing then.
  """
  @spec activity_signal() :: :fresh | {:stale, String.t()}
  def activity_signal do
    case RequestActivityScrapeWorker.last_pass() do
      nil ->
        {:stale, "no request-activity scrape has ever completed"}

      %{authoritative?: false} ->
        {:stale, "the most recent request-activity scrape could not be trusted"}

      %{completed_at: at} ->
        stale_after = 2 * RequestActivityScrapeWorker.interval_seconds()

        cond do
          RequestActivityScrapeWorker.failed_since_last_pass?() ->
            {:stale,
             "the latest request-activity scrape attempt failed after the last completed one"}

          DateTime.diff(DateTime.utc_now(), at, :second) > stale_after ->
            {:stale, "the most recent request-activity scrape completed over #{stale_after}s ago"}

          true ->
            :fresh
        end
    end
  end

  defp refuse(why) do
    # ⚠️ "refusing to sweep", never "nothing idle". See the moduledoc.
    Logger.warning(
      "sandbox: refusing to sweep for idle sandboxes -- #{why}. " <>
        "No sandbox was stopped, because a missing activity signal is not idleness."
    )

    :telemetry.execute([:lagrange, :hosting, :idle_sweep, :refused], %{count: 1}, %{reason: why})

    false
  end

  defp sweep do
    case idle_sandbox_ids() do
      [] ->
        Logger.debug("sandbox: idle sweep found nothing idle")

        :telemetry.execute(
          [:lagrange, :hosting, :idle_sweep, :swept],
          %{stopped: 0, idle: 0},
          %{}
        )

        :ok

      ids ->
        stopped = Enum.count(ids, &stop(&1))

        :telemetry.execute(
          [:lagrange, :hosting, :idle_sweep, :swept],
          %{stopped: stopped, idle: length(ids)},
          %{}
        )

        :ok
    end
  end

  # ⚠️ `Lifecycle.stop_sandbox/2` and nothing else: it takes the stopping
  # transition, writes the operation record, and fails the record when the
  # mechanism refuses. A direct `mark_stopped` leaves a container running.
  defp stop(sandbox_id) do
    _ = SnapshotCapture.capture(sandbox_id)

    case Lifecycle.stop_sandbox(sandbox_id, reason: :idle) do
      {:ok, _record} ->
        Logger.info("sandbox: stopped #{sandbox_id} for idleness")
        true

      {:error, reason} ->
        # Left running and found again next pass. A sandbox that failed to stop
        # is the safe failure of the two.
        Logger.warning("sandbox: idle stop of #{sandbox_id} failed: #{inspect(reason)}")
        false
    end
  end

  @doc """
  The sandbox ids the sweep would stop, as strings.

  Public so the selection can be tested without stopping anything -- the
  alternative is asserting on which containers died, which is a test that can
  only fail expensively.
  """
  @spec idle_sandbox_ids() :: [String.t()]
  def idle_sandbox_ids do
    # `not is_nil(last_request_at)` and the `:on_demand` mode are the two
    # exclusions, structural. See the moduledoc.
    #
    # `environment_ref` is the environment's id as text (the registry template
    # is a library and holds no foreign key into a host's tables), so there is
    # no relationship to follow and the match casts rather than comparing a uuid
    # to a string.
    #
    # An `:on_demand` environment always has a timeout (the product supplies
    # the platform default at creation), but a row that somehow does not is not
    # swept on a guessed one.
    SandboxRecord
    |> Ash.Query.filter(
      state == :running and not is_nil(last_request_at) and
        exists(
          Environment,
          # A wake leaves `last_request_at` stale: the last line counts a start too.
          type(id, :string) == parent(environment_ref) and
            availability_mode == :on_demand and
            not is_nil(idle_timeout_seconds) and
            parent(last_request_at) < datetime_add(now(), -idle_timeout_seconds, :second) and
            parent(state_changed_at) < datetime_add(now(), -idle_timeout_seconds, :second)
        )
    )
    |> Ash.Query.select([:id])
    |> Ash.read!(authorize?: false)
    |> Enum.map(&to_string(&1.id))
  end
end
