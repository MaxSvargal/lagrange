defmodule Lagrange.Tenancy.FairEngine do
  @moduledoc """
  An Oban engine that shares queue capacity across tenants instead of handing it
  to whoever enqueued first.

  `Oban.Engines.Basic` fetches strictly by `priority, scheduled_at, id`, so one
  tenant's backlog would delay every other tenant's jobs without bound.

  ## The rank is computed at fetch time

  `fetch_jobs/3` orders the available jobs by

      row_number() over (
        partition by coalesce(args->>'tenant_id', args->>'tenant', args->>'capture_id', '')
        order by priority, scheduled_at, id
      ), priority, scheduled_at, id

  so it takes every tenant's first job, then every second, and so on. It
  ranks only each waiting tenant's first `demand` jobs, found through the
  partial index `oban_jobs_fair_fetch`, so a fetch reads the tenants waiting,
  not the backlog (`tenancy/FR-020`).

  Site captures all run as the one house tenant and their jobs carry the
  capture instead, so each capture is its
  own partition: one capture's ten page jobs do not hold every later
  capture back.

  A tenant working alone takes every slot, and within one tenant `priority`
  still orders the jobs.

  Two keys: `AshOban` writes the tenant under `tenant`, the rest under
  `tenant_id`. Jobs with neither compete as one `''` pseudo-tenant.

  A producer locks up to `demand` rows of each waiting tenant and claims
  `demand` of them; the rest are free again when its transaction commits.
  `SKIP LOCKED` rechecks `state = 'available'` on each row it locks, so a
  row another producer just claimed is not taken twice.

  `snooze_job/3` passes `Basic` the row's stored `meta`, so a snooze keeps what
  `perform/1` wrote (such as the stage worker's wait counter). `rescue_jobs/3`
  leaves a job whose `meta.renewed_at`, written by `Lagrange.Platform.JobKeeper`,
  is within `rescue_after` (`platform/FR-338`). The rest go to `Basic`.
  """
  @behaviour Oban.Engine

  import Ecto.Query

  alias Oban.{Config, Engines.Basic, Job, Repo}

  @key "coalesce(args->>'tenant_id', args->>'tenant', args->>'capture_id', '')"

  @impl Oban.Engine
  def fetch_jobs(_conf, %{paused: true} = meta, _running), do: {:ok, {meta, []}}

  def fetch_jobs(_conf, %{limit: limit} = meta, running) when map_size(running) >= limit,
    do: {:ok, {meta, []}}

  def fetch_jobs(%Config{} = conf, %{} = meta, running) do
    demand = meta.limit - map_size(running)
    {owned, params} = owner_scope()

    # Each tenant's first `demand` unlocked jobs are locked inside the
    # `LATERAL`, so concurrent producers take disjoint rows; the rank sits a
    # level above, as Postgres refuses `FOR UPDATE` next to a window function.
    # Raw SQL, because neither the recursive skip scan, the window clause nor
    # a locking `LATERAL` has an Ecto expression. Each scan step and each
    # tenant's pick is one probe of `oban_jobs_fair_fetch`.
    subset_sql = """
    with recursive keys(k) as (
      (select #{@key} from #{table(conf)}
       where state = 'available' and queue = $1#{owned}
       order by 1 limit 1)
      union all
      select (select #{@key} from #{table(conf)}
              where state = 'available' and queue = $1#{owned} and #{@key} > keys.k
              order by 1 limit 1)
      from keys
      where keys.k is not null
    )
    select top.id
    from keys
    cross join lateral (
      select id, priority, scheduled_at
      from #{table(conf)}
      where state = 'available' and queue = $1 and #{@key} = keys.k
        and attempt < max_attempts#{owned}
      order by priority, scheduled_at, id
      limit $2
      for update skip locked
    ) top
    where keys.k is not null
    order by row_number() over (partition by keys.k order by top.priority, top.scheduled_at, top.id),
             top.priority, top.scheduled_at, top.id
    limit $2
    """

    Repo.transaction(conf, fn ->
      %{rows: rows} = Repo.query!(conf, subset_sql, [to_string(meta.queue), demand | params])
      ids = Enum.map(rows, fn [id] -> id end)

      # `FOR UPDATE SKIP LOCKED` holds the rows between select and update, so
      # no other producer claims a job twice.
      query =
        Job
        |> where([j], j.id in ^ids)
        |> select([j], j)

      updates = [
        set: [
          state: "executing",
          attempted_at: DateTime.utc_now(),
          attempted_by: [meta.node, meta.uuid]
        ],
        inc: [attempt: 1]
      ]

      {_count, jobs} = Repo.update_all(conf, query, updates)

      {meta, jobs}
    end)
  end

  if Mix.env() == :test do
    defp owner_scope do
      with true <- Process.get(:oban_draining) == true,
           true <- Code.ensure_loaded?(LagrangeTestKit.Queries),
           text when is_binary(text) <- LagrangeTestKit.Queries.owner_text() do
        {" and " <> LagrangeTestKit.Queries.owned_jobs("$3"), [text]}
      else
        _ -> {"", []}
      end
    end
  else
    defp owner_scope, do: {"", []}
  end

  # Oban's table prefix is configurable, so never hardcode `public.oban_jobs`.
  defp table(%Config{prefix: nil}), do: "oban_jobs"
  defp table(%Config{prefix: prefix}), do: ~s("#{prefix}"."oban_jobs")

  # Everything else is `Basic`'s, listed explicitly.
  #
  # The optional 5-arity `insert_job` and `insert_all_jobs` are absent:
  # `Basic` does not define them, so delegating would call nothing.
  @impl Oban.Engine
  defdelegate init(conf, opts), to: Basic
  @impl Oban.Engine
  defdelegate put_meta(conf, meta, key, value), to: Basic
  @impl Oban.Engine
  defdelegate check_meta(conf, meta, running), to: Basic
  @impl Oban.Engine
  defdelegate refresh(conf, meta), to: Basic
  @impl Oban.Engine
  defdelegate shutdown(conf, meta), to: Basic

  if Mix.env() == :test do
    @impl Oban.Engine
    def insert_job(conf, changeset, opts),
      do: Basic.insert_job(conf, carry_owner(changeset), opts)

    @impl Oban.Engine
    def insert_all_jobs(conf, changesets, opts),
      do: Basic.insert_all_jobs(conf, Enum.map(changesets, &carry_owner/1), opts)

    defp carry_owner(%Ecto.Changeset{} = changeset) do
      case Lagrange.Owner.lookup() do
        nil ->
          changeset

        owner ->
          meta = Ecto.Changeset.get_field(changeset, :meta) || %{}
          text = owner |> :erlang.pid_to_list() |> List.to_string()
          Ecto.Changeset.put_change(changeset, :meta, Map.put(meta, "lagrange_owner", text))
      end
    end

    defp carry_owner(changeset), do: changeset
  else
    @impl Oban.Engine
    defdelegate insert_job(conf, changeset, opts), to: Basic
    @impl Oban.Engine
    defdelegate insert_all_jobs(conf, changesets, opts), to: Basic
  end

  @impl Oban.Engine
  defdelegate stage_jobs(conf, queryable, opts), to: Basic
  @impl Oban.Engine
  defdelegate prune_jobs(conf, queryable, opts), to: Basic
  @impl Oban.Engine
  def rescue_jobs(conf, queryable, opts) do
    cut = DateTime.add(DateTime.utc_now(), -Keyword.fetch!(opts, :rescue_after), :millisecond)

    queryable
    |> where(
      [j],
      fragment("coalesce((?->>'renewed_at')::timestamptz, '-infinity') < ?", j.meta, ^cut)
    )
    |> then(&Basic.rescue_jobs(conf, &1, opts))
  end

  @impl Oban.Engine
  defdelegate check_available(conf), to: Basic
  @impl Oban.Engine
  defdelegate complete_job(conf, job), to: Basic
  @impl Oban.Engine
  defdelegate discard_job(conf, job), to: Basic
  @impl Oban.Engine
  defdelegate error_job(conf, job, seconds), to: Basic
  # Between `perform/1` returning and this call, the only writer of the row is
  # the worker that returned.
  @impl Oban.Engine
  def snooze_job(%Config{} = conf, %Job{} = job, seconds) do
    Basic.snooze_job(conf, %{job | meta: stored_meta(conf, job)}, seconds)
  end

  defp stored_meta(%Config{} = conf, %Job{id: id} = job) when is_integer(id) do
    query = Job |> where([j], j.id == ^id) |> select([j], j.meta)

    case Repo.one(conf, query) do
      %{} = meta -> meta
      _ -> job.meta
    end
  end

  defp stored_meta(_conf, %Job{meta: meta}), do: meta
  @impl Oban.Engine
  defdelegate cancel_job(conf, job), to: Basic
  @impl Oban.Engine
  defdelegate cancel_all_jobs(conf, queryable), to: Basic
  @impl Oban.Engine
  defdelegate delete_job(conf, job), to: Basic
  @impl Oban.Engine
  defdelegate delete_all_jobs(conf, queryable), to: Basic
  @impl Oban.Engine
  defdelegate retry_job(conf, job), to: Basic
  @impl Oban.Engine
  defdelegate retry_all_jobs(conf, queryable), to: Basic
  @impl Oban.Engine
  defdelegate update_job(conf, job, changes), to: Basic
end
