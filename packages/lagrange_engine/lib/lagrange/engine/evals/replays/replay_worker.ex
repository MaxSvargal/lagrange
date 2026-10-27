defmodule Lagrange.Engine.Evals.Replays.ReplayWorker do
  @moduledoc """
  Runs a started replay (`agents/FR-284`). For each item and arm:
  a house-tenant project `replay/<replay>/<item>/<arm>`, seeded from the
  item's base commit on an `app_*` route, and a run with the item's
  instruction and route, `origin: replay` and the arm forced. An item's two
  runs open its pair. The job then waits until every run has ended and
  finishes the replay.

  An arm that cannot start is logged and its side of the pair left empty;
  the replay finishes over the runs that did start.

  A `recorded` replay starts each run of the `record` replay it names again,
  as that run was started, in `replay` (`agents/FR-423`).
  """
  @moduledoc tier: :internal
  use Oban.Worker,
    queue: :experiments,
    max_attempts: 5,
    unique: [keys: [:replay_id], states: [:available, :scheduled, :executing, :retryable]]

  require Ash.Query
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Port.Live
  alias Lagrange.Engine.Evals.Replay
  alias Lagrange.Engine.Evals.Replays.Items
  alias Lagrange.Engine.Evals.Replays.Rerun
  alias Lagrange.Engine.Workspace

  @wait_seconds 60
  @starting_ref "refs/heads/main"

  @doc "Enqueues the job that runs `replay`."
  @spec enqueue(Replay.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(%Replay{id: id}), do: %{"replay_id" => id} |> new() |> Oban.insert()

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"replay_id" => id}}) do
    case Ash.get(Replay, id, authorize?: false, load: [:golden_set, :arm_a, :arm_b]) do
      {:ok, %Replay{status: :running} = replay} -> advance(replay)
      {:ok, _not_running} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Starts the items not yet started, then finishes `replay` once every run has ended."
  @spec advance(Replay.t()) :: :ok | {:snooze, pos_integer()} | {:error, term()}
  def advance(%Replay{} = replay) do
    house = Items.house_tenant_id()

    with {:ok, scope} <- Lagrange.Scope.for_tenant(house),
         {:ok, pairs} <- Engine.replay_pairs(replay.id, authorize?: false) do
      started = MapSet.new(pairs, & &1.item_key)

      start_items(replay, started, scope)

      if ended?(replay) do
        with {:ok, _finished} <- Engine.finish_replay(replay, %{}, authorize?: false), do: :ok
      else
        {:snooze, @wait_seconds}
      end
    end
  end

  defp start_items(%Replay{mode: :recorded} = replay, started, _scope) do
    replay.recorded_from_id
    |> Engine.replay_pairs!(authorize?: false)
    |> Enum.reject(&MapSet.member?(started, &1.item_key))
    |> Enum.each(&rerun_pair(replay, &1))
  end

  defp start_items(replay, started, scope) do
    replay.golden_set.items
    |> Enum.reject(&MapSet.member?(started, &1["key"]))
    |> Enum.each(&start_item(replay, &1, scope))
  end

  defp rerun_pair(replay, pair) do
    Engine.open_replay_pair!(
      %{
        replay_id: replay.id,
        item_key: pair.item_key,
        run_a_id: rerun(replay, pair.item_key, pair.run_a_id, replay.arm_a),
        run_b_id: rerun(replay, pair.item_key, pair.run_b_id, replay.arm_b)
      },
      authorize?: false
    )
  end

  defp rerun(_replay, _item_key, nil, _arm), do: nil

  defp rerun(replay, item_key, run_id, arm) do
    source = Ash.get!(Run, run_id, authorize?: false)
    name = "replay/#{replay.id}/#{item_key}/#{arm.key}"

    case Rerun.start(source.tenant_id, name, Rerun.spec(source), %{
           origin: :replay,
           executor_mode: :replay,
           experiment_arm_id: source.experiment_arm_id
         }) do
      {:ok, run} ->
        run.id

      {:error, reason} ->
        Logger.warning("replay #{replay.id}: #{name} did not start: #{inspect(reason)}")
        nil
    end
  end

  defp start_item(replay, item, scope) do
    Engine.open_replay_pair!(
      %{
        replay_id: replay.id,
        item_key: item["key"],
        run_a_id: start_arm(replay, item, replay.arm_a, scope),
        run_b_id: start_arm(replay, item, replay.arm_b, scope)
      },
      authorize?: false
    )
  end

  defp start_arm(replay, item, arm, scope) do
    house = Lagrange.Scope.tenant_id(scope)
    name = "replay/#{replay.id}/#{item["key"]}/#{arm.key}"
    actor = %{owner_ref: house}

    with {:ok, project} <- Workspace.create_project(house, name, actor: actor),
         {:ok, environment_id} <- seed(item, project, house, actor),
         {:ok, thread} <- Engine.open_thread(house, project.id, %{title: name}, scope: scope),
         {:ok, view} <-
           Live.start_run(thread.id, item["instruction"],
             scope: scope,
             route: String.to_existing_atom(item["route"]),
             pipeline: pipeline(item),
             route_decided_by: :person,
             route_reason: :person,
             origin: :replay,
             executor_mode: executor_mode(replay),
             experiment_arm_id: arm.id,
             environment_id: environment_id
           ) do
      view.id
    else
      {:error, reason} ->
        Logger.warning("replay #{replay.id}: #{name} did not start: #{inspect(reason)}")
        nil
    end
  end

  defp executor_mode(%Replay{mode: :record}), do: :record
  defp executor_mode(%Replay{mode: :recorded}), do: :replay
  defp executor_mode(%Replay{}), do: :live

  defp pipeline(%{"pipeline" => name}) when is_binary(name) and name != "",
    do: String.to_existing_atom(name)

  defp pipeline(_item), do: nil

  defp seed(%{"route" => "app_" <> _size, "base" => base}, project, house, actor) do
    with {:ok, source} <- base_environment(base["project_id"], actor),
         {:ok, environment} <-
           Workspace.create_environment(
             %{
               project_id: project.id,
               name: source.name,
               target_stack: source.target_stack,
               template_name: source.template_name,
               network_allowlist: source.network_allowlist,
               purpose: :development
             },
             actor: actor
           ),
         {:ok, from} <- Workspace.workspace_for(house, source.id),
         {:ok, root} <- Workspace.ensure_workspace_for(house, environment.id),
         :ok <- storage(root),
         {:ok, _sha} <- Workspace.fetch_commit(root, from, base["commit"]),
         {:ok, _sha} <- Workspace.publish_ref(root, @starting_ref, base["commit"]) do
      {:ok, environment.id}
    end
  end

  defp seed(_item, _project, _house, _actor), do: {:ok, nil}

  defp base_environment(project_id, actor) do
    case Workspace.list_environments(
           actor: actor,
           query: [filter: [project_id: project_id, purpose: :development]]
         ) do
      {:ok, [environment | _more]} -> {:ok, environment}
      {:ok, []} -> {:error, {:no_base_environment, project_id}}
      error -> error
    end
  end

  defp storage(nil), do: {:error, :no_storage_root}
  defp storage(_root), do: :ok

  defp ended?(replay) do
    run_ids =
      replay.id
      |> Engine.replay_pairs!(authorize?: false)
      |> Enum.flat_map(&[&1.run_a_id, &1.run_b_id])
      |> Enum.reject(&is_nil/1)

    Run
    |> Ash.Query.filter(id in ^run_ids and state not in ^Run.terminal_states())
    |> Ash.exists?(authorize?: false)
    |> Kernel.not()
  end
end
