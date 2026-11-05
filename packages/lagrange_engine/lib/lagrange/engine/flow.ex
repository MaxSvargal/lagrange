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

  alias Lagrange.Engine.Flow.Settings

  @doc """
  A flow run's state and its steps, oldest first, read under the caller's
  `scope:` (`engine/FR-555`). Each step names who acted, the run's stored
  actor reference as `actor_ref`, and for an action step the resource and
  action it ran as `action_ref`.

  In flow words (`engine/FR-563`): `step` is the step the run is on,
  `finished` the names of the steps it finished in order, `asks` its open
  asks as `%{step:, gate_id:, kind:}`, and `outcome` its terminal state, or
  `nil` while it runs. `settings` and `settings_version` are the settings
  the run pinned at admission, cast through the flow's schema, and the row
  version they came from, `nil` for code defaults (`engine/FR-553`).
  """
  @terminal [:completed, :failed, :cancelled, :expired]

  @spec status(Ash.UUID.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def status(run_id, opts) do
    with {:ok, run} <- Lagrange.Engine.get_run(run_id, opts),
         {:ok, stages} <- Lagrange.Engine.list_stages_for_run(run_id, opts),
         {:ok, gates} <- open_gates(run_id, opts) do
      {:ok,
       %{
         run_id: run.id,
         state: run.state,
         step: run.current_stage,
         finished: for(%{finished_at: %DateTime{}} = stage <- stages, do: stage.role),
         asks: asks(gates, stages),
         outcome: if(run.state in @terminal, do: run.state),
         steps: Enum.map(stages, &step/1),
         settings: Settings.load(Lagrange.Engine.Pipelines.for_run(run), run.settings),
         settings_version: run.settings_version
       }}
    end
  end

  @doc """
  The runs admitted for `{resource, primary_key}` that the caller's `scope:`
  can read, newest first (`engine/FR-557`).
  """
  @spec runs_for({module(), term()}, keyword()) ::
          {:ok, [Lagrange.Engine.Run.t()]} | {:error, term()}
  def runs_for({resource, id}, opts) when is_atom(resource),
    do: Lagrange.Engine.list_runs_for_subject(inspect(resource), to_string(id), opts)

  defp open_gates(run_id, opts) do
    Lagrange.Engine.Gate
    |> Ash.Query.for_read(:open_for_run, %{run_id: run_id}, Keyword.take(opts, [:scope]))
    |> Ash.read(Keyword.take(opts, [:scope]))
  end

  defp asks(gates, stages) do
    role = Map.new(stages, &{&1.id, &1.role})

    for gate <- gates,
        do: %{step: Map.get(role, gate.stage_id), gate_id: gate.id, kind: gate.kind}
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
