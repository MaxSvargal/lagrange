defmodule Lagrange.Engine.Evals.Experiments.GuardrailWorker do
  @moduledoc """
  Every 15 minutes, checks each running experiment's guardrails and sample
  ratio (`agents/FR-283`): a breach stops the experiment, stopped
  by the guardrail; a skewed split pauses it. Either is audited under the
  experiment's author, marked as the guardrail's act, and broadcast on
  `Lagrange.Engine.Evals.Experiments.topic/0`.
  """
  use Oban.Worker, queue: :experiments, max_attempts: 1

  require Ash.Query
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Experiment
  alias Lagrange.Engine.Evals.ExperimentAssignment
  alias Lagrange.Engine.Evals.Experiments
  alias Lagrange.Engine.Evals.Experiments.Figures
  alias Lagrange.Engine.Evals.Experiments.Guardrails

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    Experiment
    |> Ash.Query.filter(status == :running)
    |> Ash.read!(authorize?: false)
    |> Enum.each(&check/1)
  end

  @doc "Reads `experiment`'s figures and acts on its verdict."
  @spec check(Experiment.t()) :: {:ok, Experiment.t()} | :ok | {:error, term()}
  def check(experiment) do
    arms = Engine.experiment_arms!(experiment.id, authorize?: false)
    figures = Figures.for_arms(Enum.map(arms, & &1.id))
    act(experiment, Guardrails.check(experiment, arms, figures, counts(experiment)))
  end

  @doc "Stops or pauses `experiment` as `verdict` says, audited and broadcast."
  @spec act(Experiment.t(), Guardrails.verdict()) ::
          {:ok, Experiment.t()} | :ok | {:error, term()}
  def act(_experiment, :ok), do: :ok

  def act(experiment, {:pause, code, facts}) do
    experiment
    |> Ash.Changeset.for_update(
      :pause,
      %{stop_code: code, stop_facts: facts, reason: reason(code, facts)},
      opts(experiment, code)
    )
    |> Ash.update(authorize?: false)
    |> broadcast(:paused)
  end

  def act(experiment, {:stop, code, facts}) do
    experiment
    |> Ash.Changeset.for_update(
      :stop,
      %{stopped_by: :guardrail, stop_code: code, stop_facts: facts, reason: reason(code, facts)},
      opts(experiment, code)
    )
    |> Ash.update(authorize?: false)
    |> broadcast(:stopped)
  end

  defp counts(experiment) do
    ExperimentAssignment
    |> Ash.Query.filter(experiment_id == ^experiment.id)
    |> Ash.Query.select([:arm_id])
    |> Ash.read!(authorize?: false)
    |> Enum.frequencies_by(& &1.arm_id)
  end

  defp opts(experiment, code) do
    [
      actor: author(experiment),
      authorize?: false,
      context: %{audit_metadata: %{"actor" => "guardrail", "code" => to_string(code)}}
    ]
  end

  defp author(%{author_id: nil}), do: nil

  defp author(%{author_id: id}) do
    case Lagrange.Engine.Tenants.operator(id) do
      {:ok, operator} -> operator
      {:error, _gone} -> nil
    end
  end

  defp reason(:sample_ratio, facts),
    do: "guardrail: the assignments split #{inspect(facts["assignments"])} against the weights"

  defp reason(code, facts),
    do:
      "guardrail: #{code} of #{facts["arm"]} passes #{facts["threshold"]} " <>
        "(lower bound #{facts["lower_bound"]})"

  defp broadcast({:ok, experiment} = result, event) do
    Phoenix.PubSub.broadcast(
      Lagrange.Engine.Config.pubsub(),
      Experiments.topic(),
      {:experiment, event, experiment}
    )

    result
  end

  defp broadcast({:error, error} = result, event) do
    Logger.warning(
      "experiments: the guardrail could not mark an experiment #{event}: #{inspect(error)}"
    )

    result
  end
end
