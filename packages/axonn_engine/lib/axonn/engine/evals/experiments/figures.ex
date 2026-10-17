defmodule Axonn.Engine.Evals.Experiments.Figures do
  @moduledoc """
  The figures a guardrail check reads (`agents/FR-283`): per arm,
  one row per project with its finished live runs, the runs that hit an
  engine wall, the runs that failed, and its median cost per run.

  A wall the person caused (`stopped_by_person`, `directive_mid_run`,
  `rerun_after_end`) is not an engine wall.
  """
  require Ash.Query

  alias Axonn.Engine.Run
  alias Axonn.Engine.RunWall

  @consumption Axonn.Engine.Meter.consumption()

  @person_walls [:stopped_by_person, :directive_mid_run, :rerun_after_end]

  @type project :: %{
          project_id: Ash.UUID.t(),
          runs: pos_integer(),
          walled: non_neg_integer(),
          failed: non_neg_integer(),
          median_cost: float()
        }

  @doc "The walls a person causes, which no guardrail counts."
  @spec person_walls() :: [atom()]
  def person_walls, do: @person_walls

  @doc "Per arm id, the projects' rows of the arms' finished live runs."
  @spec for_arms([Ash.UUID.t()]) :: %{Ash.UUID.t() => [project()]}
  def for_arms(arm_ids) do
    runs = runs(arm_ids)
    ids = Enum.map(runs, & &1.id)
    walled = walled(ids)
    costs = run_costs(ids)

    runs
    |> Enum.group_by(& &1.experiment_arm_id)
    |> Map.new(fn {arm_id, arm_runs} ->
      {arm_id,
       arm_runs
       |> Enum.group_by(& &1.project_id)
       |> Enum.map(fn {project_id, project_runs} ->
         %{
           project_id: project_id,
           runs: length(project_runs),
           walled: Enum.count(project_runs, &MapSet.member?(walled, &1.id)),
           failed: Enum.count(project_runs, &(&1.state == :failed)),
           median_cost: median(Enum.map(project_runs, &Map.get(costs, &1.id, 0.0)))
         }
       end)}
    end)
    |> then(&Map.merge(Map.new(arm_ids, fn id -> {id, []} end), &1))
  end

  defp runs(arm_ids) do
    Run
    |> Ash.Query.filter(
      experiment_arm_id in ^arm_ids and origin == :live and
        state in ^Run.terminal_states()
    )
    |> Ash.Query.select([:id, :project_id, :experiment_arm_id, :state])
    |> Ash.read!(authorize?: false)
  end

  defp walled(run_ids) do
    RunWall
    |> Ash.Query.filter(run_id in ^run_ids and code not in ^@person_walls)
    |> Ash.Query.select([:run_id])
    |> Ash.read!(authorize?: false)
    |> MapSet.new(& &1.run_id)
  end

  @doc "Each run's summed consumption cost in USD, by run id as a string."
  @spec run_costs([Ash.UUID.t()]) :: %{String.t() => float()}
  def run_costs(run_ids) do
    refs = Enum.map(run_ids, &to_string/1)

    @consumption
    |> Ash.Query.filter(run_ref in ^refs and not is_nil(amount))
    |> Ash.Query.select([:run_ref, :amount])
    |> Ash.read!(authorize?: false)
    |> Enum.group_by(& &1.run_ref, & &1.amount)
    |> Map.new(fn {ref, amounts} ->
      {ref, amounts |> Enum.reduce(Decimal.new(0), &Decimal.add/2) |> Decimal.to_float()}
    end)
  end

  @doc "The median of `values`, 0.0 for none."
  @spec median([number()]) :: float()
  def median([]), do: 0.0

  def median(values) do
    sorted = Enum.sort(values)
    n = length(sorted)
    mid = div(n, 2)

    if rem(n, 2) == 1,
      do: Enum.at(sorted, mid),
      else: (Enum.at(sorted, mid - 1) + Enum.at(sorted, mid)) / 2
  end
end
