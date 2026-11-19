defmodule Lagrange.Hosting.Publish.Steps do
  @moduledoc """
  The steps of a publish (`sandbox/FR-115`, `sandbox/FR-249`). Each enters
  its state on the deployment row and runs its phase. A failure in `prove`,
  `build` or `migrate` ends the row; one in `apply`, `smoke` or `ship`
  starts the rollback, and `compensate/2` of `apply` and `migrate` finishes
  it. A step reads its run from `load/1` and leaves `snapshot/1`, so each
  can run in its own job.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Credentials
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Deployment.Transitions
  alias Lagrange.Hosting.Publish.Cutover
  alias Lagrange.Hosting.Publish.Migrate
  alias Lagrange.Hosting.Publish.Phases
  alias Lagrange.Hosting.Publish.Plan
  alias Lagrange.Hosting.Slots

  @type phase :: {atom(), atom(), (map() -> term())}

  @ending [:prove, :build, :migrate]

  @doc "The working phases in order, each `{state, name, work}`."
  @spec phases() :: [phase()]
  def phases do
    [
      {:proving, :prove, &Phases.prove/1},
      {:building, :build, &Phases.build/1},
      {:migrating, :migrate, &Migrate.migrate/1},
      {:applying, :apply, &Phases.apply_tier/1},
      {:smoking, :smoke, &Phases.smoke/1}
    ]
  end

  @doc "The phase named `name`, with the work bound by `bind/2` in its place."
  @spec phase(atom()) :: phase()
  def phase(name) do
    {state, ^name, work} = List.keyfind(phases(), name, 1)
    {state, name, Lagrange.Resource.Binding.lookup({__MODULE__, name}) || work}
  end

  @doc "Binds `work` as phase `name`'s in the calling process and the processes it starts."
  @spec bind(atom(), (map() -> term())) :: :ok
  def bind(name, work) when is_function(work, 1) do
    Process.put({__MODULE__, name}, work)
    :ok
  end

  @doc """
  Runs one phase: enters its state, then its work. A refused move or a
  failure ends the row or starts its rollback.
  """
  @spec step(map(), phase()) :: {:ok, map()} | {:error, map(), {atom(), String.t()}}
  def step(run, {state, name, work}) do
    case Transitions.transition(run.deployment, run.world, state) do
      {:ok, deployment} ->
        run = %{run | deployment: deployment}

        case run_phase(work, run, name) do
          {:ok, run} -> {:ok, run}
          {:error, {phase, output}} -> failed(run, name, phase, output)
          {:error, {phase, output}, applied} -> failed(applied, name, phase, output)
        end

      {:error, {phase, output}} ->
        failed(run, name, phase, output)
    end
  end

  @doc "Ships a run whose smoke passed. A row already live has shipped."
  @spec ship(map()) :: {:ok, map()} | {:error, map(), {atom(), String.t()}}
  def ship(%{deployment: %{state: :live}} = run), do: {:ok, run}

  def ship(run) do
    case Cutover.shipped(run) do
      :ok -> {:ok, run}
      {:error, {phase, output}} -> failed(run, :ship, phase, output)
    end
  end

  @doc """
  Fails step `name` of a run a platform restart interrupted. An interrupted
  `migrate` ends `:failed`: the versions the store held before it were never
  recorded, so nothing can bound an unwind.
  """
  @spec interrupted(map(), atom()) :: {:ok, map()} | {:error, map(), {atom(), String.t()}}
  def interrupted(%{deployment: %{state: :live}} = run, :ship), do: {:ok, run}

  def interrupted(run, name) do
    output = "the platform restarted during #{name}"

    cond do
      run.deployment.state in Deployment.terminal_states() ->
        {:error, run, {name, output}}

      name == :migrate ->
        run = Cutover.begin_rollback(run, :migrate, output)

        run.deployment
        |> Transitions.fail(
          run.world,
          :rollback,
          output <>
            "; the versions the store held before it were not recorded, " <>
            "so its migrations were not unwound"
        )
        |> Transitions.transition(run.world, :failed)

        {:error, run, {name, output}}

      true ->
        failed(run, name, failure_phase(name), output)
    end
  end

  defp failed(%{deployment: %{state: :cancelled}} = run, _name, phase, output),
    do: {:error, run, {phase, output}}

  defp failed(run, :prove, phase, output) do
    if run.deployment.state == :proving,
      do: Cutover.unproven(run, output),
      else: Cutover.rolled_back(run, phase, output)

    {:error, run, {phase, output}}
  end

  defp failed(run, name, phase, output) when name in @ending do
    Cutover.rolled_back(run, phase, output)
    {:error, run, {phase, output}}
  end

  defp failed(run, _name, phase, output),
    do: {:error, Cutover.begin_rollback(run, phase, output), {phase, output}}

  defp failure_phase(:ship), do: :smoke
  defp failure_phase(name), do: name

  @doc """
  Undoes step `name` of a run whose later step failed: `apply` stops the
  candidate and re-pins the previous artifact; `migrate` unwinds this
  deployment's versions and ends the row. A row already ended is left.
  """
  @spec compensate(map(), atom()) :: :ok
  def compensate(run, name) when name in [:apply, :migrate] do
    case rolling_back(run) do
      {:ok, run} when name == :apply ->
        _ = Cutover.restored(run)
        :ok

      {:ok, run} ->
        Cutover.unwound(run)

      :ended ->
        :ok
    end
  end

  def compensate(_run, _name), do: :ok

  defp rolling_back(run) do
    deployment = Ash.get!(Deployment, run.deployment.id, actor: run.world.actor)
    run = %{run | deployment: deployment}

    cond do
      deployment.state in Deployment.terminal_states() ->
        :ended

      deployment.state == :rolling_back ->
        {:ok, run}

      true ->
        {:ok,
         Cutover.begin_rollback(
           run,
           stopped_phase(deployment.state),
           "the deployment stopped at #{deployment.state} without finishing it"
         )}
    end
  end

  defp stopped_phase(:awaiting_capacity), do: :build

  defp stopped_phase(state) do
    case List.keyfind(phases(), state, 0) do
      {^state, name, _work} -> name
      nil -> :admit
    end
  end

  @doc """
  One phase's work, with anything it raises or throws answered as that phase
  failing. A raise is the phase failing, not the step crashing: it rolls back
  like any other failure, with the exception as its output.
  """
  @spec run_phase((map() -> term()), map(), atom()) ::
          {:ok, map()} | {:error, {atom(), String.t()}} | {:error, {atom(), String.t()}, map()}
  def run_phase(work, run, name) do
    work.(run)
  rescue
    exception -> {:error, {name, Exception.format(:error, exception, __STACKTRACE__)}}
  catch
    kind, reason -> {:error, {name, Exception.format(kind, reason, __STACKTRACE__)}}
  end

  @doc "What a step leaves for the next one: the job's arguments and what the run placed."
  @spec snapshot(map()) :: map()
  def snapshot(run) do
    %{
      "deployment_id" => run.deployment.id,
      "environment_id" => run.world.target.id,
      "source_environment_id" => run.world.source.id,
      "project_id" => run.world.project_id,
      "tenant_id" => run.world.tenant_id,
      "commit_sha" => run.world[:commit],
      "record_id" => run.record && run.record.id,
      "migrated" => is_map(run.record) and Map.has_key?(run.record, :credential),
      "serving" => serving(run.serving),
      "slot" => run.slot,
      "address" => run.address,
      "before" => run.before
    }
  end

  @doc "The run a snapshot names, read back from the rows it points at."
  @spec load(map()) :: {:ok, map()} | {:error, term()}
  def load(snapshot) do
    with {:ok, world} <- Plan.world(snapshot),
         {:ok, deployment} <-
           Ash.get(Deployment, snapshot["deployment_id"], actor: world.actor),
         {:ok, plan} <- Plan.admitted(world, deployment),
         {:ok, record, credential} <- placed(snapshot["record_id"]) do
      {:ok,
       %{
         world: world,
         plan: plan,
         deployment: deployment,
         before: snapshot["before"] || [],
         sandbox: record && Slots.sandbox(record),
         record: migrated(record, credential, snapshot["migrated"]),
         credential: credential,
         serving: serving(snapshot["serving"]),
         slot: snapshot["slot"],
         address: snapshot["address"]
       }}
    end
  end

  defp placed(nil), do: {:ok, nil, nil}

  defp placed(record_id) do
    with {:ok, record} <- Hosting.get_sandbox(record_id, authorize?: false) do
      case Credentials.fetch(record.id) do
        {:ok, credential} -> {:ok, record, credential}
        {:error, _none} -> {:ok, record, nil}
      end
    end
  end

  defp migrated(record, credential, true) when is_map(record),
    do: Map.put(record, :credential, credential)

  defp migrated(record, _credential, _migrated), do: record

  defp serving(:root), do: "root"
  defp serving("root"), do: :root
  defp serving(other), do: other
end
