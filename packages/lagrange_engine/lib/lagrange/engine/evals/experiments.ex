defmodule Lagrange.Engine.Evals.Experiments do
  @moduledoc """
  Assigns a run's project to an arm of the experiment running on its route
  (`agents/FR-283`), and says which arm a run resolves on.

  A project in the allocation is put in an arm by two stable hashes of the
  experiment's key and the project, and the assignment is recorded once. A
  replay run and a run of the house tenant are never assigned. Assignment
  never delays or fails a run: any error starts it on control, and is logged.
  """
  require Ash.Query
  require Logger

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Evals.Experiment
  alias Lagrange.Engine.Evals.ExperimentArm
  alias Lagrange.Engine.Evals.ExperimentAssignment

  @buckets 10_000

  @doc "The PubSub topic an experiment's guardrail stop or pause is broadcast on."
  @spec topic() :: String.t()
  def topic, do: "agents:experiments"

  @doc "Subscribe the calling process to the operators' experiments topic."
  @spec subscribe() :: :ok | {:error, term()}
  def subscribe, do: Phoenix.PubSub.subscribe(Lagrange.Engine.Config.pubsub(), topic())

  @doc "The arm `run`'s project is on in the experiment running on its route, or `nil` for control."
  @spec arm_for(Run.t(), keyword()) :: Ash.UUID.t() | nil
  def arm_for(run, opts \\ [])

  def arm_for(%Run{origin: :replay}, _opts), do: nil

  def arm_for(%Run{} = run, opts) do
    with %Experiment{} = experiment <- running(run.route),
         %{house?: false, plan: plan} <- tenant(run.tenant_id),
         true <- experiment.plans == [] or plan in experiment.plans do
      assigned(experiment, run, opts) || assign(experiment, run, opts)
    else
      _not_eligible -> nil
    end
  rescue
    error ->
      Logger.warning(
        "experiments: run of project #{run.project_id} starts on control, the assignment " <>
          "failed: #{Exception.message(error)}"
      )

      nil
  end

  @doc """
  The arm `run` resolves its profile on: its recorded arm while that arm's
  experiment is running, else `nil`. A replay's forced arm always applies.
  """
  @spec resolving_arm(Run.t()) :: Ash.UUID.t() | nil
  def resolving_arm(%Run{experiment_arm_id: nil}), do: nil
  def resolving_arm(%Run{origin: :replay, experiment_arm_id: arm_id}), do: arm_id

  def resolving_arm(%Run{experiment_arm_id: arm_id}) do
    ExperimentArm
    |> Ash.Query.filter(id == ^arm_id and experiment.status == :running)
    |> Ash.exists?(authorize?: false)
    |> if(do: arm_id)
  end

  @doc "The arm a project in the allocation falls into, by the arms' weights; `nil` outside it."
  @spec pick(Experiment.t(), [ExperimentArm.t()], Ash.UUID.t()) :: ExperimentArm.t() | nil
  def pick(%Experiment{key: key, allocation_percent: percent}, arms, project_id) do
    if :erlang.phash2({key, project_id}, @buckets) < percent * div(@buckets, 100) do
      total = arms |> Enum.map(& &1.weight) |> Enum.sum()
      point = :erlang.phash2({key, project_id, :arm}, total)

      Enum.reduce_while(arms, 0, fn arm, below ->
        if point < below + arm.weight, do: {:halt, arm}, else: {:cont, below + arm.weight}
      end)
    end
  end

  defp running(route) do
    Experiment
    |> Ash.Query.for_read(:running_for_route, %{route: route}, authorize?: false)
    |> Ash.read_one!(authorize?: false)
  end

  defp tenant(tenant_id),
    do: Lagrange.Engine.Tenants.fetch!(tenant_id, [:id, :plan, :house?])

  defp assigned(experiment, run, opts) do
    ExperimentAssignment
    |> Ash.Query.for_read(
      :for_project,
      %{experiment_id: experiment.id, project_id: run.project_id},
      scope: opts[:scope],
      authorize?: authorize?(opts)
    )
    |> Ash.read_one!()
    |> case do
      nil -> nil
      assignment -> assignment.arm_id
    end
  end

  defp assign(experiment, run, opts) do
    arms =
      ExperimentArm
      |> Ash.Query.for_read(:for_experiment, %{experiment_id: experiment.id}, authorize?: false)
      |> Ash.read!(authorize?: false)

    case pick(experiment, arms, run.project_id) do
      nil -> nil
      arm -> record(experiment, run, arm, opts)
    end
  end

  defp record(experiment, run, arm, opts) do
    ExperimentAssignment
    |> Ash.Changeset.for_create(
      :assign,
      %{
        tenant_id: run.tenant_id,
        experiment_id: experiment.id,
        project_id: run.project_id,
        arm_id: arm.id
      },
      scope: opts[:scope],
      authorize?: authorize?(opts)
    )
    |> Ash.create()
    |> case do
      {:ok, assignment} -> assignment.arm_id
      {:error, error} -> assigned(experiment, run, opts) || raise Ash.Error.to_error_class(error)
    end
  end

  defp authorize?(opts), do: not is_nil(opts[:scope])
end
