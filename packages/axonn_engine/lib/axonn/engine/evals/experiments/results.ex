defmodule Axonn.Engine.Evals.Experiments.Results do
  @moduledoc """
  What an experiment's page shows (`admin-console/FR-030`): per arm, the
  projects assigned and the finished live runs, the verifier pass rate, the
  median and p95 run duration, the median cost per run, the wall rate and its
  top walls; and each guardrail's reading against control, read through
  `Axonn.Engine.Evals.Experiments.Guardrails.readings/3`, the numbers the guardrail
  stop acts on.

  A walled run is one with an engine wall; walls a person caused are not
  counted, as the guardrail does not count them.
  """
  import Ash.Expr, only: [expr: 1]
  require Ash.Query

  alias Axonn.Engine
  alias Axonn.Engine.Pipelines
  alias Axonn.Engine.Run
  alias Axonn.Engine.Evals.ExperimentAssignment
  alias Axonn.Engine.Evals.Experiments.Figures
  alias Axonn.Engine.Evals.Experiments.Guardrails
  alias Axonn.Engine.Performance.Percentile
  alias Axonn.Engine.Artifact
  alias Axonn.Engine.RunWall

  @top_walls 3

  @doc "The page's figures for `experiment`: its arms, each arm's figures, and the guardrail readings."
  @spec for_experiment(Axonn.Engine.Evals.Experiment.t()) :: map()
  def for_experiment(experiment) do
    arms = Engine.experiment_arms!(experiment.id, authorize?: false)
    figures = Figures.for_arms(Enum.map(arms, & &1.id))
    assigned = assigned(experiment)

    %{
      arms: Enum.map(arms, &arm(&1, experiment, Map.get(assigned, &1.id, 0))),
      enough?: arms != [] and Guardrails.enough?(experiment, arms, figures),
      guardrails: Guardrails.readings(experiment, arms, figures)
    }
  end

  defp arm(arm, experiment, projects) do
    runs = finished(arm.id)

    {:ok, counts} =
      Ash.aggregate(
        runs,
        [
          {:runs, :count, []},
          {:p50_ms, :custom, span(0.5)},
          {:p95_ms, :custom, span(0.95)},
          {:walled, :count,
           query: [
             filter:
               expr(
                 exists(
                   RunWall,
                   run_id == parent(id) and code not in ^Figures.person_walls()
                 )
               )
           ]}
        ],
        authorize?: false
      )

    %{
      arm: arm,
      projects: projects,
      runs: counts.runs,
      enough?: counts.runs >= experiment.min_runs_per_arm,
      verifier_pass_rate: verifier_pass_rate(arm.id),
      p50_ms: counts.p50_ms,
      p95_ms: counts.p95_ms,
      median_cost: median_cost(runs),
      wall_rate: rate(counts.walled, counts.runs),
      top_walls: top_walls(arm.id)
    }
  end

  defp finished(arm_id) do
    Run
    |> Ash.Query.filter(
      experiment_arm_id == ^arm_id and origin == :live and state in ^Run.terminal_states()
    )
  end

  defp span(p),
    do: [
      type: :float,
      implementation: {Percentile, p: p, of: {:span, :started_at, :terminated_at}}
    ]

  defp assigned(experiment) do
    ExperimentAssignment
    |> Ash.Query.filter(experiment_id == ^experiment.id)
    |> Ash.Query.select([:arm_id])
    |> Ash.read!(authorize?: false)
    |> Enum.frequencies_by(& &1.arm_id)
  end

  defp verifier_pass_rate(arm_id) do
    judges = Pipelines.roles_with(Pipelines.configured(), :judges)

    {:ok, counts} =
      Artifact
      |> Ash.Query.filter(
        type == :stage_output and stage.role in ^judges and run.experiment_arm_id == ^arm_id and
          run.origin == :live and run.state in ^Run.terminal_states() and
          not is_nil(content["verified"])
      )
      |> Ash.aggregate(
        [
          {:verdicts, :count, []},
          {:passed, :count, query: [filter: expr(type(content["verified"], :boolean) == true)]}
        ],
        authorize?: false
      )

    rate(counts.passed, counts.verdicts)
  end

  defp median_cost(runs) do
    ids = runs |> Ash.Query.select([:id]) |> Ash.read!(authorize?: false) |> Enum.map(& &1.id)

    case ids do
      [] ->
        nil

      ids ->
        costs = Figures.run_costs(ids)
        Figures.median(Enum.map(ids, &Map.get(costs, to_string(&1), 0.0)))
    end
  end

  defp walls(arm_id) do
    RunWall
    |> Ash.Query.filter(
      run.experiment_arm_id == ^arm_id and run.origin == :live and
        run.state in ^Run.terminal_states() and code not in ^Figures.person_walls()
    )
  end

  defp top_walls(arm_id) do
    codes =
      arm_id
      |> walls()
      |> Ash.Query.distinct(:code)
      |> Ash.Query.select([:code])
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.code)

    case codes do
      [] ->
        []

      codes ->
        {:ok, counts} =
          arm_id
          |> walls()
          |> Ash.aggregate(
            Enum.map(codes, &{&1, :count, query: [filter: expr(code == ^&1)]}),
            authorize?: false
          )

        counts
        |> Enum.sort_by(fn {code, count} -> {-count, to_string(code)} end)
        |> Enum.take(@top_walls)
    end
  end

  defp rate(_part, 0), do: nil
  defp rate(part, whole), do: part / whole
end
