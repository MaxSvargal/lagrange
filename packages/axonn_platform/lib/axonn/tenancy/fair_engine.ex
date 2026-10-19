defmodule Axonn.Tenancy.FairEngine do
  @moduledoc """
  An Oban engine that shares queue capacity across tenants instead of handing it
  to whoever enqueued first.

  `Oban.Engines.Basic` fetches strictly by `priority, scheduled_at, id`, so one
  tenant's backlog would delay every other tenant's jobs without bound.

  ## The rank is computed at fetch time

  `fetch_jobs/3` orders the available jobs by

      row_number() over (
        partition by coalesce(args->>'tenant_id', args->>'tenant', args->>'capture_id')
        order by priority, scheduled_at, id
      ), priority, scheduled_at, id

  so it takes every tenant's first job, then every second, and so on.

  Site captures all run as the one house tenant and their jobs carry the
  capture instead, so each capture is its
  own partition: one capture's ten page jobs do not hold every later
  capture back (`design/FR-269`).

  Not a `priority` stamped at enqueue: `Oban.insert_all/1` stamps a whole batch
  before any of it counts as depth. A tenant working alone takes every slot,
  and within one tenant `priority` still orders the jobs.

  Two keys: `AshOban` writes the tenant under `tenant`, the rest under
  `tenant_id`. Jobs with neither compete as one `NULL` pseudo-tenant.

  `state = 'available'` is checked in the CTE and again on the locking select:
  overlapping snapshots can see a row another producer just claimed.

  `snooze_job/3` passes `Basic` the row's stored `meta`, so a snooze keeps what
  `perform/1` wrote (such as the engine's stage worker's wait
  counter). Every other callback is delegated to `Basic`.
  """
  @behaviour Oban.Engine

  import Ecto.Query

  alias Oban.{Config, Engines.Basic, Job, Repo}

  @impl Oban.Engine
  def fetch_jobs(_conf, %{paused: true} = meta, _running), do: {:ok, {meta, []}}

  def fetch_jobs(_conf, %{limit: limit} = meta, running) when map_size(running) >= limit,
    do: {:ok, {meta, []}}

  def fetch_jobs(%Config{} = conf, %{} = meta, running) do
    demand = meta.limit - map_size(running)

    # The rank lives in a CTE and the lock on the outer select: Postgres
    # refuses `FOR UPDATE` near a window function. Raw SQL, because neither
    # the window clause nor `FOR UPDATE OF <alias>` has an Ecto expression.
    subset_sql = """
    with ranked as (
      select id,
             row_number() over (
               partition by coalesce(args->>'tenant_id', args->>'tenant', args->>'capture_id')
               order by priority, scheduled_at, id
             ) as rnk,
             priority, scheduled_at
      from #{table(conf)}
      where state = 'available' and queue = $1
    )
    select j.id
    from #{table(conf)} j
    join ranked r on r.id = j.id
    where j.state = 'available' and j.attempt < j.max_attempts
    order by r.rnk, r.priority, r.scheduled_at, j.id
    limit $2
    for update of j skip locked
    """

    Repo.transaction(conf, fn ->
      %{rows: rows} = Repo.query!(conf, subset_sql, [to_string(meta.queue), demand])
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
    def insert_job(conf, changeset, opts), do: Basic.insert_job(conf, carry_owner(changeset), opts)

    @impl Oban.Engine
    def insert_all_jobs(conf, changesets, opts),
      do: Basic.insert_all_jobs(conf, Enum.map(changesets, &carry_owner/1), opts)

    defp carry_owner(%Ecto.Changeset{} = changeset) do
      case Axonn.Owner.lookup() do
        nil ->
          changeset

        owner ->
          meta = Ecto.Changeset.get_field(changeset, :meta) || %{}
          text = owner |> :erlang.pid_to_list() |> List.to_string()
          Ecto.Changeset.put_change(changeset, :meta, Map.put(meta, "axonn_owner", text))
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
  defdelegate rescue_jobs(conf, queryable, opts), to: Basic
  @impl Oban.Engine
  defdelegate check_available(conf), to: Basic
  @impl Oban.Engine
  defdelegate complete_job(conf, job), to: Basic
  @impl Oban.Engine
  defdelegate discard_job(conf, job), to: Basic
  @impl Oban.Engine
  defdelegate error_job(conf, job, seconds), to: Basic
  # See the moduledoc. Between `perform/1` returning and this call, the only
  # writer of the row is the worker that returned.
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
