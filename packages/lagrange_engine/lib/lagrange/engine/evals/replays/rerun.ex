defmodule Lagrange.Engine.Evals.Replays.Rerun do
  @moduledoc """
  A run started again as it was first started (`agents/FR-423`): its
  instruction, route, pipeline and first stage's input, in a project and
  thread of its own, in an executor mode. A `recorded` replay and the golden
  set fixtures repeat runs through it, and `await/2` drives them to their end.
  """
  @moduledoc tier: :internal
  require Ash.Query
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Workers.StageWorker

  @type spec :: %{
          required(:instruction) => String.t(),
          required(:route) => atom() | nil,
          required(:pipeline) => atom() | nil,
          required(:role) => atom(),
          required(:pass) => atom() | nil,
          required(:input) => map()
        }

  @poll_ms 100
  @await_ms 600_000

  @doc "How `run` was started: its admission and its first stage's input."
  @spec spec(Run.t()) :: spec()
  def spec(%Run{} = run) do
    first =
      Stage
      |> Ash.Query.filter(run_id == ^run.id)
      |> Ash.Query.sort(inserted_at: :asc, id: :asc)
      |> Ash.Query.limit(1)
      |> Ash.read_one!(authorize?: false)

    %{
      instruction: run.instruction,
      route: run.route,
      pipeline: run.pipeline,
      role: (first && first.role) || run.starting_stage,
      pass: first && first.pass,
      input: (first && first.input) || %{}
    }
  end

  @doc "A spec in JSON form, for a fixture."
  @spec dump(spec()) :: map()
  def dump(spec) do
    %{
      "instruction" => spec.instruction,
      "route" => spec.route && to_string(spec.route),
      "pipeline" => spec.pipeline && to_string(spec.pipeline),
      "role" => to_string(spec.role),
      "pass" => spec.pass && to_string(spec.pass),
      "input" => spec.input
    }
  end

  @doc "A spec read back from `dump/1`'s form."
  @spec load(map()) :: spec()
  def load(map) do
    %{
      instruction: map["instruction"],
      route: atom(map["route"]),
      pipeline: atom(map["pipeline"]),
      role: atom(map["role"]),
      pass: atom(map["pass"]),
      input: map["input"] || %{}
    }
  end

  defp atom(nil), do: nil
  defp atom(name), do: String.to_existing_atom(name)

  @doc """
  Starts `spec` again in `tenant_id` under the project name `name`, admitted
  with `attrs` (`:executor_mode`, `:origin`, `:experiment_arm_id`,
  `:environment_id`).
  """
  @spec start(Ash.UUID.t(), String.t(), spec(), map()) :: {:ok, Run.t()} | {:error, term()}
  def start(tenant_id, name, spec, attrs) do
    with {:ok, run} <- admit(tenant_id, name, spec, attrs),
         :ok <- enqueue(run, spec) do
      {:ok, run}
    end
  end

  @doc "Admits `spec` as `start/4` does, leaving its first stage unqueued."
  @spec admit(Ash.UUID.t(), String.t(), spec(), map()) :: {:ok, Run.t()} | {:error, term()}
  def admit(tenant_id, name, spec, attrs) do
    actor = %{owner_ref: tenant_id}

    with {:ok, scope} <- Lagrange.Scope.for_tenant(tenant_id),
         {:ok, project} <- Lagrange.Engine.Workspace.create_project(tenant_id, name, actor: actor),
         {:ok, thread} <- Engine.open_thread(tenant_id, project.id, %{title: name}, scope: scope),
         {:ok, run} <-
           attrs
           |> Map.put_new(:environment_id, Ash.UUID.generate())
           |> Map.merge(%{
             tenant_id: tenant_id,
             thread_id: thread.id,
             project_id: project.id,
             instruction: spec.instruction,
             route: spec.route,
             pipeline: spec.pipeline,
             starting_stage: spec.role
           })
           |> Map.reject(fn {_field, value} -> is_nil(value) end)
           |> Engine.admit_run(scope: scope) do
      {:ok, run}
    end
  end

  @doc "Queues the first stage of a run `admit/4` admitted."
  @spec enqueue(Run.t(), spec()) :: :ok | {:error, term()}
  def enqueue(%Run{} = run, spec) do
    with {:ok, _job} <- StageWorker.enqueue(run, step(spec), spec.input), do: :ok
  end

  defp step(%{role: role, pass: nil}), do: role
  defp step(%{role: role, pass: pass}), do: {role, pass}

  @doc """
  Waits until every run in `run_ids` has ended, answering them. Under
  `Oban.Testing`'s manual mode the stage queue is drained here, since no
  queue runs on its own.
  """
  @spec await([Ash.UUID.t()], non_neg_integer()) :: [Run.t()]
  def await(run_ids, timeout_ms \\ @await_ms) do
    deadline = Lagrange.Engine.Clock.monotonic_time(:millisecond) + timeout_ms
    wait(run_ids, deadline)
  end

  defp wait(run_ids, deadline) do
    drain()
    runs = Ash.read!(Ash.Query.filter(Run, id in ^run_ids), authorize?: false)

    cond do
      Enum.all?(runs, &(&1.state in Run.terminal_states())) ->
        runs

      Lagrange.Engine.Clock.monotonic_time(:millisecond) > deadline ->
        Logger.warning("replay: #{length(run_ids)} runs did not end before the deadline")
        runs

      true ->
        Process.sleep(@poll_ms)
        wait(run_ids, deadline)
    end
  end

  defp drain do
    if Oban.config().testing == :manual,
      do: Oban.drain_queue(queue: :stages, with_recursion: true)
  end
end
