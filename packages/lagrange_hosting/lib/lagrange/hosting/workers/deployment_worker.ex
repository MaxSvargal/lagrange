defmodule Lagrange.Hosting.Workers.DeploymentWorker do
  @moduledoc """
  One publish, off the press that asked for it.

  A publish takes minutes (git transfer, compile, migration, smoke gate),
  so it runs as a job: closing the tab must not end the deployment.

  `unique: [keys: [:environment_id]]`: two publishes into one environment
  would share a workspace and a store. A press against a busy environment
  is refused at the insert, read off Oban's `conflict?`, never answered as
  success.

  The job admits the row and hands it to the walker
  (`Lagrange.Hosting.Publish.Walker`), which runs `Lagrange.Hosting.Publish.Steps`
  as a flow: `prove → build → migrate → apply → smoke → ship`, each step its
  own job, so a restart resumes at the step it interrupted.

  It does not retry (`max_attempts: 1`): a second admission would open a
  second row.
  """
  @moduledoc tier: :public
  use Lagrange.Tenancy.Workers.TenantWorker,
    queue: :deployment,
    max_attempts: 1,
    unique: [period: 3600, keys: [:environment_id], states: :incomplete]

  alias Lagrange.Hosting.AdvisoryLock
  alias Lagrange.Hosting.Deployment
  alias Lagrange.Hosting.Deployment.Transitions
  alias Lagrange.Hosting.Provision
  alias Lagrange.Hosting.Publish.Phases
  alias Lagrange.Hosting.Publish.Plan
  alias Lagrange.Hosting.Publish.Steps
  alias Lagrange.Hosting.Publish.Walker

  require Logger

  @doc """
  The job one press enqueues.

  Identifiers rather than structs, as every worker here: a job row outlives the
  process that inserted it and a struct serialized into args is read back
  stale.
  """
  @spec job(String.t(), String.t(), String.t(), String.t(), String.t() | nil) ::
          Oban.Job.changeset()
  def job(environment_id, source_environment_id, project_id, tenant_id, commit_sha \\ nil) do
    %{
      "environment_id" => environment_id,
      "source_environment_id" => source_environment_id,
      "project_id" => project_id,
      "tenant_id" => tenant_id
    }
    |> then(&if(commit_sha, do: Map.put(&1, "commit_sha", commit_sha), else: &1))
    |> new()
  end

  @impl Lagrange.Tenancy.Workers.TenantWorker
  def perform_scoped(%Oban.Job{args: args}, _scope) do
    with {:ok, world} <- Plan.world(args),
         {:ok, plan} <- Plan.plan(world),
         {:ok, deployment} <- admit_once(world, plan) do
      admitted(world, plan, deployment)
    else
      :in_flight -> :ok
      {:error, reason} -> refused(args, reason)
    end
  end

  @doc false
  # A second job for one environment (a previous release's name, or a
  # uniqueness window that lapsed) ends without acting while one is in flight.
  def admit_once(world, plan) do
    AdvisoryLock.with_environment(world.target.id, fn ->
      if in_flight?(world.target.id) do
        Logger.warning("deployment into #{world.target.id} skipped: one is already in flight")
        :in_flight
      else
        admit(world, plan)
      end
    end)
  end

  defp in_flight?(environment_ref) do
    Deployment
    |> Ash.Query.for_read(:in_flight_for, %{environment_refs: [environment_ref]})
    |> Ash.exists?(authorize?: false)
  end

  defp admit(world, plan) do
    Ash.create(
      Deployment,
      %{
        owner_ref: world.actor.owner_ref,
        environment_ref: world.target.id,
        artifact_ref: plan.artifact.id,
        tier: plan.tier,
        tier_reason: plan.tier_reason,
        previous_artifact_ref: plan.previous && plan.previous.id
      },
      action: :admit,
      actor: world.actor
    )
  end

  # ⚠️ The mechanism is asked, never the current address: a stopped target
  # has no address yet and still publishes. The question is whether the
  # stack has a service port, which `Provision.service_port/1` answers.
  defp admitted(world, plan, deployment) do
    case Provision.service_port(world.target) do
      nil -> unroutable(world, deployment)
      port when is_integer(port) -> walked(world, plan, deployment)
    end
  end

  defp walked(world, plan, deployment) do
    run = run(world, plan, deployment)

    case Walker.module!().start(Steps.snapshot(run), world.scope) do
      :ok ->
        :ok

      {:error, reason} ->
        deployment
        |> Transitions.fail(world, :admit, "the walk could not start: #{inspect(reason)}")
        |> Transitions.transition(world, :failed)

        :ok
    end
  end

  defp unroutable(world, deployment) do
    deployment
    |> Transitions.fail(world, :admit, """
    this environment's stack (#{inspect(world.target.target_stack)}) exposes no service \
    port, so nothing published here could ever be reached by a visitor. Publishing \
    into it would report a release that no request can arrive at.\
    """)
    |> Transitions.transition(world, :failed)

    :ok
  end

  @doc """
  Walks an admitted deployment through `Lagrange.Hosting.Publish.Steps` in this
  process, then ships it or rolls it back: the flow's walk without its jobs.
  """
  @spec deploy(map(), map(), Deployment.t()) :: :ok
  def deploy(world, plan, deployment), do: walk(run(world, plan, deployment), phases())

  defp run(world, plan, deployment) do
    %{
      world: world,
      plan: plan,
      deployment: deployment,
      before: [],
      sandbox: nil,
      record: nil,
      credential: nil,
      serving: nil,
      slot: nil,
      address: nil
    }
  end

  @doc false
  # The walk over `phases`, then the ship, with each finished step's
  # compensation run newest first on a failure, as the flow's runner does.
  @spec walk(map(), [Steps.phase()]) :: :ok
  def walk(run, phases) do
    phases
    |> Enum.reduce_while({:ok, run, []}, fn {_state, name, _work} = phase, {:ok, run, done} ->
      case Steps.step(run, phase) do
        {:ok, run} -> {:cont, {:ok, run, [{name, run} | done]}}
        {:error, _run, _failure} -> {:halt, {:error, done}}
      end
    end)
    |> case do
      {:ok, run, done} ->
        case Steps.ship(run) do
          {:ok, _run} -> :ok
          {:error, _run, _failure} -> compensate(done)
        end

      {:error, done} ->
        compensate(done)
    end
  end

  defp compensate(done), do: Enum.each(done, fn {name, run} -> Steps.compensate(run, name) end)

  @doc false
  defdelegate phases(), to: Steps

  @doc false
  # The walk's states in order, for `WalkMatchesGraphTest` to check against
  # the resource's declared transitions.
  @spec phase_states() :: [atom()]
  def phase_states, do: Enum.map(phases(), &elem(&1, 0))

  @doc "One phase's work, with a raise or throw answered as that phase failing."
  defdelegate run_phase(work, run, name), to: Steps

  # ⚠️ `:ok`, not `{:error, reason}`: a refusal has nothing to retry, and one
  # that opened a deployment row has already recorded itself there.
  defp refused(args, reason) do
    Logger.error("""
    publish to environment #{args["environment_id"]} could not start:

    #{Transitions.describe(reason)}
    """)

    :ok
  end

  # The phases
  defdelegate starts_from_prebuilt?(answer), to: Phases

  # The migrate phase
  defdelegate migrate(run), to: Lagrange.Hosting.Publish.Migrate

  # Shipping, rollback and the switch
  defdelegate cutover(arg1), to: Lagrange.Hosting.Publish.Cutover
  defdelegate switch_over(run, outcome), to: Lagrange.Hosting.Publish.Cutover
end
