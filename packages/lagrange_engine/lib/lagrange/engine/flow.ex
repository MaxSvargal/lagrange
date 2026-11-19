defmodule Lagrange.Engine.Flow do
  @moduledoc """
  The DSL a product declares a long process in (`agents/FR-461`): the
  pipeline's sections, a `flow` section of steps, and the model executor's
  `model` section. `Lagrange.Engine.Flow.Info` reads the steps.
  Its functions are a product's one entry to a process run: `start/3`,
  `signal/4`, `status/2` and `runs_for/2` (`engine/FR-574`), and
  `start_child/4` and `join_child/2` for a child beside its parent (`engine/FR-607`).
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

  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Flow.Settings
  alias Lagrange.Engine.Flow.Signals
  alias Lagrange.Engine.Port.AgentRuns.Refused

  @doc """
  Admits a run of `flow` on `input` in the `scope:` tenant and queues its
  first step (`engine/FR-574`). It acts for the scope's actor, or for no
  person with `actor: :platform` (`engine/FR-554`); `subject: {resource,
  primary_key}` names the record it is for, read as the caller
  (`engine/FR-557`). A refusal is a `Lagrange.Engine.Port.AgentRuns.Refused`
  and records no run.
  """
  @spec start(module(), map(), keyword()) ::
          {:ok, Lagrange.Engine.Run.t()} | {:error, Refused.t()}
  def start(flow, input, opts) do
    with {:error, error} <- Runner.start(flow, input, opts), do: {:error, Refused.from(error)}
  end

  @doc """
  Starts a run of `flow` on `input` beside `parent`, which goes on without
  waiting for it (`engine/FR-607`): the start a `detached:` step makes, for a
  parent of any kind. Options: `:parent` (`:cancel`, the default, or
  `:detach`), and `:scope` or `authorize?: false`.
  """
  @spec start_child(Lagrange.Engine.Run.t(), module(), map(), keyword()) ::
          {:ok, Lagrange.Engine.Run.t()} | {:error, term()}
  defdelegate start_child(parent, flow, input, opts \\ []), to: Runner, as: :start_detached

  @doc """
  Reads a child `start_child/4` started for `parent`, at the parent's join:
  `"state"` and the `"result"` of its last finished step. A child still
  running is cancelled first, so the join never waits (`engine/FR-607`). A run
  that is not `parent`'s child raises `ArgumentError`.
  """
  @spec join_child(Lagrange.Engine.Run.t(), Ash.UUID.t()) :: %{String.t() => term()}
  defdelegate join_child(parent, child_id), to: Runner, as: :join

  @doc "The Oban worker that runs a process run's steps, for a test that performs or lists its jobs."
  @spec worker() :: module()
  def worker, do: Lagrange.Engine.Workers.StageWorker

  @doc """
  Sends the run `run_id` the signal `name` with `payload`, read under the
  caller's `scope:` (`engine/FR-574`): kept until a `wait on: {:signal,
  name}` takes it. `:ok` only when it was written; a run already over
  takes none and refuses with `reason: :run_finished` and its state as
  `detail` (`engine/FR-572`). A refusal is a
  `Lagrange.Engine.Port.AgentRuns.Refused`.
  """
  @spec signal(Ash.UUID.t(), atom(), map(), keyword()) :: :ok | {:error, Refused.t()}
  def signal(run_id, name, payload, opts) do
    with {:error, error} <- Signals.send(run_id, name, payload, opts),
         do: {:error, Refused.from(error)}
  end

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
