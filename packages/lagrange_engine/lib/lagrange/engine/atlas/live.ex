defmodule Lagrange.Engine.Atlas.Live do
  @moduledoc """
  What runs on this node now: queues, harness processes, stage leases,
  sandboxes and the last day's invariant walls, the latest 200
  (`admin-console/FR-027`).
  Read-only platform work, so its reads span tenants.
  """
  import Ecto.Query

  require Ash.Query

  alias Lagrange.Engine.Grants
  alias Lagrange.Engine.Observer
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunWall
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Workspace

  @registries [
    {Lagrange.Engine.Runtime, :invocation},
    {Lagrange.Engine.StageRunner.Registry, :stage}
  ]

  @default_late_after 120
  @walls 200

  @type t :: %{
          at: DateTime.t(),
          queues: [map()],
          processes: [map()],
          leases: [map()],
          sandboxes: [map()],
          walls: [map()]
        }

  @doc """
  Seconds an available job may wait on `queue` before it is late: the
  queue's entry in this module's `:late_after` config, else 120.
  """
  @spec late_after(atom() | String.t()) :: pos_integer()
  def late_after(queue) do
    :lagrange_engine
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:late_after, %{})
    |> Enum.find_value(@default_late_after, fn {name, seconds} ->
      if to_string(name) == to_string(queue), do: seconds
    end)
  end

  @doc "The live work at `opts[:now]` (default now)."
  @spec snapshot(keyword()) :: t()
  def snapshot(opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &Lagrange.Engine.Clock.now/0)
    product = Observer.live_registries(Pipelines.observer())
    entries = registry_entries(product)
    leases = leases()
    runs = runs(Enum.map(leases, & &1.run_id) ++ for(%{run_id: id} <- entries, do: id))
    states = product_states(product, entries)
    grant_keys = Map.new(for {_registry, kind, grant_key} <- product, do: {kind, grant_key})
    grants = Grants.held()

    %{
      at: now,
      queues: queues(now),
      processes: Enum.map(entries, &process(&1, runs, states, {grants, grant_keys}, now)),
      leases: Enum.map(leases, &lease(&1, runs, now)),
      sandboxes: Workspace.live_sandboxes(),
      walls: walls(now)
    }
  end

  defp queues(now) do
    configured = Lagrange.Engine.Config.queues()

    counts =
      Oban.Job
      |> where([j], j.state in ["available", "executing", "scheduled"])
      |> group_by([j], [j.queue, j.state])
      |> select([j], {j.queue, j.state, count(j.id), min(j.scheduled_at)})
      |> Lagrange.Resource.repo().all()

    names =
      Enum.uniq(Enum.map(configured, fn {name, _} -> to_string(name) end) ++ queue_names(counts))

    for name <- names do
      rows = for {^name, state, count, oldest} <- counts, into: %{}, do: {state, {count, oldest}}
      oldest = with {_count, at} <- rows["available"], do: at
      age = oldest && max(DateTime.diff(now, oldest), 0)

      %{
        name: name,
        available: count(rows, "available"),
        executing: count(rows, "executing"),
        scheduled: count(rows, "scheduled"),
        oldest_age: age,
        late?: is_integer(age) and age > late_after(name)
      }
    end
  end

  defp queue_names(counts), do: for({name, _, _, _} <- counts, do: name)

  defp count(rows, state), do: rows |> Map.get(state, {0, nil}) |> elem(0)

  defp registry_entries(product) do
    product = for {registry, kind, _grant_key} <- product, do: {registry, kind}

    for {registry, kind} <- @registries ++ Workspace.registries() ++ product,
        Process.whereis(registry),
        {key, pid, value} <-
          Registry.select(registry, [{{:"$1", :"$2", :"$3"}, [], [{{:"$1", :"$2", :"$3"}}]}]) do
      entry(kind, key, pid, value)
    end
  end

  defp entry(:invocation, {:invocation, run_id}, pid, value),
    do: %{kind: :invocation, key: run_id, run_id: run_id, pid: pid, value: value}

  defp entry(:stage, run_id, pid, value),
    do: %{kind: :stage, key: run_id, run_id: run_id, pid: pid, value: value}

  defp entry(kind, key, pid, value),
    do: %{kind: kind, key: to_string(key), run_id: nil, pid: pid, value: value}

  # A product's processes are described by the product
  # (`Lagrange.Engine.Observer`): `{state, started_at, ended?}` per key.
  defp product_states(product, entries) do
    for {_registry, kind, _grant_key} <- product, into: %{} do
      keys = for %{kind: ^kind, key: key} <- entries, do: key
      {kind, Observer.live_states(Pipelines.observer(), kind, keys)}
    end
  end

  defp process(%{kind: kind, key: key, run_id: run_id, pid: pid}, runs, states, grants, now) do
    {state, started_at, ended?} =
      case kind do
        kind when is_map_key(states, kind) ->
          Map.get(states[kind], key, {nil, nil, true})

        :sandbox_watcher ->
          {nil, nil, false}

        _run ->
          case runs[run_id] do
            nil -> {nil, nil, true}
            run -> {run.state, run.stage_started_at, run.state in Run.terminal_states()}
          end
      end

    %{
      kind: kind,
      key: key,
      run_id: run_id,
      pid: inspect(pid),
      state: state,
      age: started_at && DateTime.diff(now, started_at),
      tools: tools(grants, kind, key),
      orphan?: ended?
    }
  end

  defp tools({grants, grant_keys}, kind, key) do
    scope = Map.get(grant_keys, kind, :run_id)

    grants
    |> Enum.filter(&(Map.get(&1, scope) == key))
    |> Enum.flat_map(fn grant ->
      names = Map.keys(Grants.ceilings(grant.scope))
      if is_list(grant[:allow]), do: Enum.filter(names, &(&1 in grant.allow)), else: names
    end)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp leases do
    Run
    |> Ash.Query.filter(not is_nil(stage_lease_holder))
    |> Ash.Query.select([:id, :state, :stage_lease_holder, :stage_lease_expires_at])
    |> Ash.read!(authorize?: false)
    |> Enum.map(
      &%{
        run_id: &1.id,
        holder: &1.stage_lease_holder,
        expires_at: &1.stage_lease_expires_at
      }
    )
  end

  defp lease(lease, runs, now) do
    run = runs[lease.run_id]

    Map.merge(lease, %{
      state: run && run.state,
      lapsed?: DateTime.compare(lease.expires_at || now, now) == :lt,
      orphan?: is_nil(run) or run.state in Run.terminal_states()
    })
  end

  defp runs([]), do: %{}

  defp runs(ids) do
    ids = Enum.uniq(ids)

    started =
      Stage
      |> Ash.Query.filter(run_id in ^ids)
      |> Ash.Query.select([:run_id, :started_at])
      |> Ash.read!(authorize?: false)
      |> Enum.group_by(& &1.run_id, & &1.started_at)
      |> Map.new(fn {id, times} -> {id, Enum.max(times, DateTime, fn -> nil end)} end)

    Run
    |> Ash.Query.filter(id in ^ids)
    |> Ash.Query.select([:id, :state, :started_at])
    |> Ash.read!(authorize?: false)
    |> Map.new(&{&1.id, %{state: &1.state, stage_started_at: started[&1.id] || &1.started_at}})
  end

  defp walls(now) do
    since = DateTime.add(now, -24, :hour)

    RunWall
    |> Ash.Query.filter(kind == :invariant and detected_at >= ^since)
    |> Ash.Query.sort(detected_at: :desc)
    |> Ash.Query.limit(@walls)
    |> Ash.Query.select([:run_id, :code, :detected_at, :repaired_at])
    |> Ash.read!(authorize?: false)
    |> Enum.map(
      &%{
        run_id: &1.run_id,
        code: &1.code,
        detected_at: &1.detected_at,
        repaired_in: &1.repaired_at && DateTime.diff(&1.repaired_at, &1.detected_at)
      }
    )
  end
end
