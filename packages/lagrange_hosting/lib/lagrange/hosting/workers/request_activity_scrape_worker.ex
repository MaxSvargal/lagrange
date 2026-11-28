defmodule Lagrange.Hosting.Workers.RequestActivityScrapeWorker do
  @moduledoc """
  Asks the proxy which hostnames were requested, and writes the answer onto
  the sandboxes serving them. Caddy is on the tenant data path, so a
  per-host request counter, read over the admin socket, is all the
  platform knows of use.

  ## ⚠️ A pass is either authoritative or it writes nothing

  A pass writes `record_request` only when it can name an increase against a
  previous pass. Anything else is a failed observation, never idleness:

  | Situation | Why it is not idleness |
  |---|---|
  | the admin socket is unreachable | traffic is unknown, not zero |
  | the body does not parse | the same, one layer up |
  | the metric is absent, with no reload the platform made | nothing served since the last reload; completes and logs at debug |
  | the `host` label is absent | per-host metrics are off, or Caddy's shape moved |
  | there is no previous pass | the counter is a total since the proxy started |
  | a counter went **down**, with no reload the platform made | the proxy restarted and reset its counters |

  The last three record `authoritative: false` on `meta`, and the sweep refuses
  to act while the latest scrape says so: a proxy restart costs one interval of
  idle-stop, never a wrong stop.

  ## A reload the platform made is a known reset (`routing/FR-060`)

  `pass_before_reload/0` runs a pass right before a route write and marks it once
  the write succeeds. The next pass counts from zero and is authoritative, and a
  quiet one carries the mark forward on its own row.

  A host with a request open now (`caddy_http_requests_in_flight` above zero) is
  recorded on every pass, authoritative or not.

  A deployment with no proxy (the edge reconciler disarmed) is not scraped: the
  pass completes with no `meta`, which `last_pass/0` reads as not authoritative.
  `interval_seconds` sets this cron and the sweep's. Tenant context: none.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :hosting_idle, max_attempts: 3

  import Ecto.Query, only: [from: 2]

  alias Lagrange.Hosting.Routing.CaddyClient
  alias Lagrange.Hosting.Routing.CaddyMetrics
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.SandboxRecord

  require Ash.Query

  @in_flight_metric "caddy_http_requests_in_flight"
  require Logger

  # ⚠️ A sandbox stops between its idle timeout and one interval after it, so a
  # timeout shorter than about three intervals is meaningless.
  @default_interval_seconds 300

  @doc """
  The scrape interval, in seconds. Read by
  `Lagrange.Hosting.Workers.IdleSandboxSweepWorker` to size its staleness guard, so the two
  cannot disagree about how long ago is too long ago.
  """
  @spec interval_seconds() :: pos_integer()
  def interval_seconds do
    :lagrange_hosting
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:interval_seconds, @default_interval_seconds)
  end

  @doc """
  The most recent completed pass, or `nil` when there has never been one.

  `%{counts: %{host => number}, authoritative?: boolean, reload_follows?: boolean,
  completed_at: DateTime}`.
  Public because it is the sweep's guard, and a guard that could only be
  observed by watching a sandbox not get stopped is a guard nothing can test.
  """
  @spec last_pass() ::
          %{
            counts: map(),
            authoritative?: boolean(),
            reload_follows?: boolean(),
            completed_at: DateTime.t()
          }
          | nil
  def last_pass do
    worker = inspect(__MODULE__)

    query =
      from(j in Oban.Job,
        where: j.worker == ^worker and j.state == "completed",
        where: not is_nil(j.completed_at),
        order_by: [desc: j.completed_at],
        limit: 1,
        select: %{meta: j.meta, completed_at: j.completed_at}
      )

    case Lagrange.Resource.repo().one(query) do
      nil -> nil
      row -> as_pass(row)
    end
  end

  @doc """
  Whether an attempt at a pass failed after the last completed one
  (`sandbox/FR-250`): a job left `retryable` or `discarded`, or one running
  its retry, whose last attempt began later than the newest completed pass.

  `last_pass/0` keeps reading the completed row, so a failure never replaces
  the baseline; the sweep asks this beside it. A later completed pass, a
  retry's own success included, makes the answer `false` again.
  """
  @spec failed_since_last_pass?() :: boolean()
  def failed_since_last_pass? do
    worker = inspect(__MODULE__)

    query =
      from(j in Oban.Job,
        where: j.worker == ^worker,
        where:
          j.state in ["retryable", "discarded"] or (j.state == "executing" and j.attempt > 1),
        where:
          j.attempted_at >
            fragment(
              "(SELECT max(c.completed_at) FROM oban_jobs c WHERE c.worker = ? AND c.state = 'completed')",
              ^worker
            ),
        select: 1,
        limit: 1
      )

    Lagrange.Resource.repo().one(query) == 1
  end

  @doc false
  @spec pass_before_reload() :: (-> :ok) | nil
  def pass_before_reload do
    repo = Lagrange.Resource.repo()

    job =
      %{}
      |> new(state: "executing")
      |> repo.insert!()

    case perform(%Oban.Job{id: job.id}) do
      :ok ->
        repo.update_all(from(j in Oban.Job, where: j.id == ^job.id),
          set: [state: "completed", completed_at: DateTime.utc_now()]
        )

        fn -> mark_reload(job.id) end

      {:error, _reason} ->
        repo.delete!(job)
        nil
    end
  end

  defp mark_reload(job_id) do
    Lagrange.Resource.repo().update_all(
      from(j in Oban.Job,
        where: j.id == ^job_id,
        update: [set: [meta: fragment("? || '{\"reload_follows\": true}'::jsonb", j.meta)]]
      ),
      []
    )

    :ok
  end

  defp as_pass(%{meta: meta, completed_at: completed_at}) do
    meta = meta || %{}

    %{
      counts: Map.get(meta, "request_counts") || %{},
      # ⚠️ Defaults to `false`, so a row written before this key existed, or by
      # anything that is not this worker, refuses to authorise a sweep rather
      # than authorising one by omission.
      authoritative?: Map.get(meta, "authoritative") == true,
      reload_follows?: Map.get(meta, "reload_follows") == true,
      completed_at: DateTime.from_naive!(completed_at, "Etc/UTC")
    }
  end

  @impl Oban.Worker
  def perform(%Oban.Job{id: job_id}) do
    if proxied?() do
      scrape(job_id)
    else
      :ok
    end
  end

  defp proxied? do
    Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing.CaddyReconciler, [])[
      :enabled
    ] == true
  end

  defp scrape(job_id) do
    # ⚠️ One timestamp for the whole pass, taken with the read: `record_request`
    # is handed the time of the observation, not of each write.
    observed_at = DateTime.utc_now()

    with {:ok, body} <- read() do
      open = open_hosts(body)

      case CaddyMetrics.parse(body) do
        {:ok, counts} -> write(job_id, counts, open, observed_at)
        {:error, :metric_absent} -> quiet(job_id, open, observed_at)
        {:error, reason} -> refuse(reason, nil)
      end
    end
  end

  defp read do
    case CaddyClient.metrics() do
      {:ok, body} ->
        {:ok, body}

      {:error, reason} ->
        # ⚠️ An error return, not `:ok`. The job must NOT complete: a completed
        # row is what tells the sweep the platform can see, and completing on a
        # failed read would licence a blind sweep.
        refuse(:unreachable, reason)
    end
  end

  # ⚠️ A proxy that served nothing since its last reload completes non-authoritative with
  # no counts, unless the platform marked that reload: absence must not licence a sweep.
  defp quiet(job_id, open, observed_at) do
    follows? = match?(%{reload_follows?: true}, last_pass())
    written = record(open, observed_at)

    Logger.debug(
      "routing: request-activity scrape found no caddy_http_* metric; the proxy " <>
        "has served no request since its last reload. Pass completed, " <>
        "authoritative: #{follows?}."
    )

    remember(job_id, %{}, follows?, observed_at, %{"reload_follows" => follows?})

    :telemetry.execute(
      [:lagrange, :routing, :request_activity, :scraped],
      %{hosts: 0, active_hosts: length(open), recorded: written},
      %{authoritative?: follows?, observed_at: observed_at}
    )

    :ok
  end

  defp refuse(reason, detail) do
    Logger.warning(
      "routing: request-activity scrape could not read the proxy (#{reason}" <>
        if(detail, do: ": #{inspect(detail)}", else: "") <>
        "). No activity was recorded; this is a failed observation, not an " <>
        "observation of no activity."
    )

    :telemetry.execute([:lagrange, :routing, :request_activity, :failed], %{count: 1}, %{
      reason: reason
    })

    {:error, reason}
  end

  defp write(job_id, counts, open, observed_at) do
    previous = last_pass()
    {increased, authoritative?} = increases(counts, previous)

    hosts = Enum.uniq(if(authoritative?, do: increased, else: []) ++ open)
    written = record(hosts, observed_at)

    remember(job_id, counts, authoritative?, observed_at)

    :telemetry.execute(
      [:lagrange, :routing, :request_activity, :scraped],
      %{hosts: map_size(counts), active_hosts: length(hosts), recorded: written},
      %{authoritative?: authoritative?, observed_at: observed_at}
    )

    :ok
  end

  defp increases(_counts, nil), do: {[], false}

  defp increases(counts, %{reload_follows?: true}) do
    {for({host, value} <- counts, above?(value, nil), do: host), true}
  end

  defp increases(_counts, %{counts: previous}) when map_size(previous) == 0, do: {[], false}

  defp increases(counts, %{counts: previous}) do
    # ⚠️ Any decrease disqualifies the WHOLE pass: a proxy restart resets every
    # host at once, so the other hosts' baseline no longer exists either.
    if Enum.any?(counts, fn {host, value} -> below?(value, Map.get(previous, host)) end) do
      {[], false}
    else
      {for({host, value} <- counts, above?(value, Map.get(previous, host)), do: host), true}
    end
  end

  defp below?(_value, nil), do: false
  defp below?(value, was) when is_number(value) and is_number(was), do: value < was
  defp below?(_value, _was), do: false

  defp above?(value, nil) when is_number(value), do: value > 0
  defp above?(value, was) when is_number(value) and is_number(was), do: value > was
  defp above?(_value, _was), do: false

  defp record([], _observed_at), do: 0

  defp record(hosts, observed_at) do
    hosts
    |> environment_refs()
    |> hosting_records()
    |> Enum.reduce(0, fn record, written ->
      case Ash.update(record, %{observed_at: observed_at},
             action: :record_request,
             authorize?: false
           ) do
        {:ok, _updated} ->
          written + 1

        {:error, reason} ->
          Logger.warning(
            "routing: recording request activity for sandbox #{record.id} failed: " <>
              inspect(reason)
          )

          written
      end
    end)
  end

  # ⚠️ Only `:active` registrations, and a hostname with none is skipped in
  # silence. The proxy also counts the platform's own hostnames and anything
  # else pointed at it, and neither has a sandbox to record against.
  defp environment_refs(hosts) do
    DomainRegistration
    |> Ash.Query.filter(hostname in ^hosts and status == :active and is_nil(released_at))
    |> Ash.read(authorize?: false)
    |> case do
      {:ok, registrations} ->
        registrations |> Enum.map(&to_string(&1.environment_id)) |> Enum.uniq()

      {:error, _reason} ->
        []
    end
  end

  defp hosting_records([]), do: []

  defp hosting_records(refs) do
    SandboxRecord
    |> Ash.Query.filter(environment_ref in ^refs)
    |> Ash.read(authorize?: false)
    |> case do
      {:ok, records} -> records
      {:error, _reason} -> []
    end
  end

  # ⚠️ Written before the job completes: Oban's own completion does not touch `meta`.
  defp open_hosts(body) do
    case CaddyMetrics.parse(body, metric: @in_flight_metric) do
      {:ok, gauges} -> for {host, open} <- gauges, open > 0, do: host
      {:error, _reason} -> []
    end
  end

  defp remember(job_id, counts, authoritative?, observed_at, mark \\ %{}) do
    meta =
      Map.merge(mark, %{
        "request_counts" => counts,
        "authoritative" => authoritative?,
        "observed_at" => DateTime.to_iso8601(observed_at)
      })

    Lagrange.Resource.repo().update_all(from(j in Oban.Job, where: j.id == ^job_id),
      set: [meta: meta]
    )

    :ok
  end
end
