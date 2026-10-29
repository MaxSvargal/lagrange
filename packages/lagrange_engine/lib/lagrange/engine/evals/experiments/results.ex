defmodule Lagrange.Engine.Evals.Experiments.Results do
  @moduledoc """
  What an experiment's page shows (`admin-console/FR-030`): per arm, the
  projects assigned and the finished live runs, the verifier pass rate, the
  median and p95 run duration, the median cost per run, the wall rate and its
  top walls; and each guardrail's reading against control, read through
  `Lagrange.Engine.Evals.Experiments.Guardrails.readings/3`, the numbers the guardrail
  stop acts on.

  A walled run is one with an engine wall; walls a person caused are not
  counted, as the guardrail does not count them.
  """
  import Ash.Expr, only: [expr: 1]
  import Ecto.Query, only: [from: 2, group_by: 3, join: 5, select: 3, where: 3]
  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Evals.ExperimentAssignment
  alias Lagrange.Engine.Evals.Experiments.Figures
  alias Lagrange.Engine.Evals.Experiments.Guardrails
  alias Lagrange.Engine.Artifact

  @top_walls 3

  @doc "The page's figures for `experiment`: its arms, each arm's figures, and the guardrail readings."
  @spec for_experiment(Lagrange.Engine.Evals.Experiment.t()) :: map()
  def for_experiment(experiment) do
    arms = Engine.experiment_arms!(experiment.id, authorize?: false)
    arm_ids = Enum.map(arms, & &1.id)
    runs = Figures.runs(arm_ids)
    figures = Figures.by_project(runs, arm_ids)
    spans = spans(arm_ids)
    walls = top_walls(arm_ids)
    assigned = assigned(experiment)
    runs = Enum.group_by(runs, & &1.arm_id)

    %{
      arms:
        Enum.map(arms, fn arm ->
          arm_runs = Map.get(runs, arm.id, [])
          count = length(arm_runs)
          {p50_ms, p95_ms} = Map.get(spans, arm.id, {nil, nil})

          %{
            arm: arm,
            projects: Map.get(assigned, arm.id, 0),
            runs: count,
            enough?: count >= experiment.min_runs_per_arm,
            verifier_pass_rate: verifier_pass_rate(arm.id),
            p50_ms: p50_ms,
            p95_ms: p95_ms,
            median_cost: if(arm_runs != [], do: Figures.median(Enum.map(arm_runs, & &1.cost))),
            wall_rate: rate(Enum.count(arm_runs, & &1.walled?), count),
            top_walls: Map.get(walls, arm.id, [])
          }
        end),
      enough?: arms != [] and Guardrails.enough?(experiment, arms, figures),
      guardrails: Guardrails.readings(experiment, arms, figures)
    }
  end

  defp finished(arm_ids) do
    from(r in "engine_runs",
      where:
        r.experiment_arm_id in ^Enum.map(arm_ids, &Ecto.UUID.dump!/1) and r.origin == "live" and
          r.state in ^Enum.map(Run.terminal_states(), &to_string/1)
    )
  end

  defp spans([]), do: %{}

  defp spans(arm_ids) do
    arm_ids
    |> finished()
    |> group_by([r], r.experiment_arm_id)
    |> select([r], %{
      arm_id: r.experiment_arm_id,
      p50_ms:
        fragment(
          "percentile_cont(0.5) WITHIN GROUP (ORDER BY extract(epoch from (? - ?)) * 1000)",
          r.terminated_at,
          r.started_at
        ),
      p95_ms:
        fragment(
          "percentile_cont(0.95) WITHIN GROUP (ORDER BY extract(epoch from (? - ?)) * 1000)",
          r.terminated_at,
          r.started_at
        )
    })
    |> Lagrange.Resource.repo().all()
    |> Map.new(&{Ecto.UUID.load!(&1.arm_id), {&1.p50_ms, &1.p95_ms}})
  end

  defp assigned(experiment) do
    ExperimentAssignment
    |> Ash.Query.filter(experiment_id == ^experiment.id)
    |> Ash.Query.select([:arm_id])
    |> Ash.read!(authorize?: false)
    |> Enum.frequencies_by(& &1.arm_id)
  end

  defp verifier_pass_rate(arm_id) do
    pipeline = Pipelines.configured()
    judges = if pipeline, do: Pipelines.roles_with(pipeline, :judges), else: []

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

  defp top_walls([]), do: %{}

  defp top_walls(arm_ids) do
    arm_ids
    |> finished()
    |> join(:inner, [r], w in "engine_run_walls", on: w.run_id == r.id)
    |> where([_r, w], w.code not in ^Enum.map(Figures.person_walls(), &to_string/1))
    |> group_by([r, w], [r.experiment_arm_id, w.code])
    |> select([r, w], {r.experiment_arm_id, w.code, count()})
    |> Lagrange.Resource.repo().all()
    |> Enum.group_by(
      fn {arm_id, _code, _count} -> Ecto.UUID.load!(arm_id) end,
      fn {_arm_id, code, count} -> {String.to_existing_atom(code), count} end
    )
    |> Map.new(fn {arm_id, counts} ->
      {arm_id,
       counts
       |> Enum.sort_by(fn {code, count} -> {-count, to_string(code)} end)
       |> Enum.take(@top_walls)}
    end)
  end

  defp rate(_part, 0), do: nil
  defp rate(part, whole), do: part / whole
end
