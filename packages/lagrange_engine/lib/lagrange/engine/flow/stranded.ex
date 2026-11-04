defmodule Lagrange.Engine.Flow.Stranded do
  @moduledoc """
  Flow runs a deploy left `running` with no stage job to move them
  (`agents/FR-543`), and their ending with `:flow_changed`.
  """
  @moduledoc tier: :public

  import Ecto.Query

  import Ash.Expr, only: [expr: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Workers.StageWorker

  @live ~w(available scheduled executing retryable)

  @doc "The `running` flow runs with no available, scheduled or executing stage job."
  @spec list() :: [Run.t()]
  def list do
    names = flow_names()
    moving = moving_run_ids()

    Engine.list_live_runs!(
      query: [filter: expr(state == :running and pipeline in ^names and id not in ^moving)],
      authorize?: false
    )
  end

  @doc "Ends each of `runs` with `:flow_changed`, naming its flow and step."
  @spec finish([Run.t()]) :: [Run.t()]
  def finish(runs) do
    for run <- runs do
      {:ok, failed} =
        Engine.fail_run(
          run,
          :flow_changed,
          %{
            detail: %{
              "flow" => Atom.to_string(run.pipeline),
              "step" => run.current_stage && Atom.to_string(run.current_stage)
            }
          },
          authorize?: false
        )

      failed
    end
  end

  @doc """
  Lists the stranded flow runs, one line each, and with `apply?` ends them.
  For `Lagrange.Platform.Release.operator_command/1`.
  """
  @spec report(boolean()) :: {:ok, String.t()}
  def report(apply?) do
    runs = list()
    if apply?, do: finish(runs)
    verb = if apply?, do: "ended", else: "stranded"
    lines = for run <- runs, do: "#{run.id} #{run.pipeline} #{run.current_stage}"
    {:ok, Enum.join(["#{length(runs)} flow runs #{verb}" | lines], "\n")}
  end

  defp flow_names do
    for name <- Pipelines.names(),
        {:ok, module} = Pipelines.fetch(name),
        Info.native?(module),
        do: name
  end

  defp moving_run_ids do
    worker = inspect(StageWorker)

    from(j in Oban.Job,
      where: j.worker == ^worker and j.state in @live,
      select: fragment("?->>'run_id'", j.args)
    )
    |> then(&Oban.Repo.all(Oban.config(), &1))
  end
end
