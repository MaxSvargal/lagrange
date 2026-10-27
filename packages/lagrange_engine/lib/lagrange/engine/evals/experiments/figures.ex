defmodule Lagrange.Engine.Evals.Experiments.Figures do
  @moduledoc """
  The figures a guardrail check reads (`agents/FR-283`): per arm,
  one row per project with its finished live runs, the runs that hit an
  engine wall, the runs that failed, and its median cost per run.

  A wall the person caused (`stopped_by_person`, `directive_mid_run`,
  `rerun_after_end`) is not an engine wall.
  """
  @moduledoc tier: :internal
  import Ecto.Query, only: [from: 2]
  require Ash.Query

  alias Lagrange.Engine.Run

  @consumption Lagrange.Engine.Meter.consumption()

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
  def for_arms(arm_ids), do: arm_ids |> runs() |> by_project(arm_ids)

  @doc """
  Each finished live run of `arm_ids`, one grouped statement: its arm,
  project and state, whether an engine wall stopped it, and its summed cost
  in USD.
  """
  @spec runs([Ash.UUID.t()]) :: [
          %{
            id: Ash.UUID.t(),
            arm_id: Ash.UUID.t(),
            project_id: Ash.UUID.t(),
            state: atom(),
            walled?: boolean(),
            cost: float()
          }
        ]
  def runs([]), do: []

  def runs(arm_ids) do
    from(r in "engine_runs",
      left_join: c in ^Lagrange.Engine.Meter.consumption_table(),
      on: c.run_ref == fragment("?::text", r.id) and not is_nil(c.amount),
      where:
        r.experiment_arm_id in ^Enum.map(arm_ids, &Ecto.UUID.dump!/1) and r.origin == "live" and
          r.state in ^Enum.map(Run.terminal_states(), &to_string/1),
      group_by: r.id,
      select: %{
        id: r.id,
        arm_id: r.experiment_arm_id,
        project_id: r.project_id,
        state: r.state,
        walled?:
          fragment(
            "EXISTS (SELECT 1 FROM engine_run_walls AS w WHERE w.run_id = ? AND NOT w.code = ANY(?))",
            r.id,
            type(^Enum.map(@person_walls, &to_string/1), {:array, :string})
          ),
        cost: sum(c.amount)
      }
    )
    |> Lagrange.Resource.repo().all()
    |> Enum.map(fn run ->
      %{
        run
        | id: Ecto.UUID.load!(run.id),
          arm_id: Ecto.UUID.load!(run.arm_id),
          project_id: Ecto.UUID.load!(run.project_id),
          state: String.to_existing_atom(run.state),
          cost: if(run.cost, do: Decimal.to_float(run.cost), else: 0.0)
      }
    end)
  end

  @doc "`runs/1`'s rows as `for_arms/1` reads them: per arm id, a row per project."
  @spec by_project([map()], [Ash.UUID.t()]) :: %{Ash.UUID.t() => [project()]}
  def by_project(runs, arm_ids) do
    runs
    |> Enum.group_by(& &1.arm_id)
    |> Map.new(fn {arm_id, arm_runs} ->
      {arm_id,
       arm_runs
       |> Enum.group_by(& &1.project_id)
       |> Enum.map(fn {project_id, project_runs} ->
         %{
           project_id: project_id,
           runs: length(project_runs),
           walled: Enum.count(project_runs, & &1.walled?),
           failed: Enum.count(project_runs, &(&1.state == :failed)),
           median_cost: median(Enum.map(project_runs, & &1.cost))
         }
       end)}
    end)
    |> then(&Map.merge(Map.new(arm_ids, fn id -> {id, []} end), &1))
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
