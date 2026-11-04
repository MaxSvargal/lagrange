defmodule Lagrange.Engine.Flow do
  @moduledoc """
  The DSL a product declares a long process in (`agents/FR-461`): the
  pipeline's sections, a `flow` section of steps, and the model executor's
  `model` section. `Lagrange.Engine.Flow.Info` reads the steps.
  """
  @moduledoc tier: :extension
  use Spark.Dsl,
    default_extensions: [
      extensions: [
        Lagrange.Engine.Pipeline.Dsl.Extension,
        Lagrange.Engine.Flow.Dsl.Extension,
        Lagrange.Engine.Executors.Model.Dsl,
        Lagrange.Engine.Flow.Observability
      ]
    ]

  @doc """
  A flow run's state and its steps, oldest first, read under the caller's
  `scope:` (`engine/FR-555`). Each step names who acted, the run's stored
  actor reference as `actor_ref`, and for an action step the resource and
  action it ran as `action_ref`.
  """
  @spec status(Ash.UUID.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def status(run_id, opts) do
    with {:ok, run} <- Lagrange.Engine.get_run(run_id, opts),
         {:ok, stages} <- Lagrange.Engine.list_stages_for_run(run_id, opts) do
      {:ok, %{run_id: run.id, state: run.state, steps: Enum.map(stages, &step/1)}}
    end
  end

  defp step(stage) do
    %{
      name: stage.role,
      item: stage.item,
      attempt: stage.attempt,
      outcome: stage.outcome,
      finished_at: stage.finished_at,
      actor_ref: stage.actor_ref,
      action_ref: stage.action_ref
    }
  end
end
