defmodule Lagrange.Engine.Roles.Context do
  @moduledoc """
  Everything one role execution is allowed to know.

  A role receives this struct and nothing else: which run it belongs to, which
  row it is writing and whose tenant it acts as are arguments, so a role cannot
  reach for an ambient one. A process-dictionary tenant would be absent in an
  Oban attempt, an agent process or a resumed stage.

  ## The scope is derived from the run record, every time

  `scope_for/1` reads `run.tenant_id` off the persisted row and rebuilds the
  scope from it. It is never inherited from whoever called, and it is never
  taken from job args -- see `Lagrange.Engine.Workers.StageWorker` on why that second
  source is not merely redundant but harmful.

  ⚠️ Rebuilding re-reads the tenant (`Lagrange.Scope.for_tenant/2`), so a suspended
  tenant's run refuses its next stage; the scope is never cached
  on the run struct.

  ## `role_module` is passed, not looked up here

  Resolution lives in `Lagrange.Engine.Roles.Base`. Keeping it there rather than
  here avoids a cycle between the two modules, and it lets a test hand in a
  role double without configuring a global -- which matters because a global
  role table mutated by an `async: true` test is a cross-test leak that only
  shows up under load.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage

  @enforce_keys [:run, :stage, :scope, :role_module]
  # `tools` is the token of the platform tools this stage holds, when it holds
  # any. Set by the worker around the invocation, and read by
  # `Lagrange.Engine.Roles.Model` to launch the CLI with them.
  # `resumed?` is true when the stage lost its node and is picking up its
  # own session again. Set by the worker from its job.
  # `resumed_from` is `:pause` when the job is a pause's relaunch, so the
  # resumed turn is told a person stopped it.
  # `fresh?` is true when the harness refused the session a launch resumed,
  # and the launch is made again in a new session with the full brief.
  #
  # `profiles` is the profile registry the stage read once at its start
  # (`Lagrange.Engine.Profiles.Loader.context/2`), and `prompt` the prompt
  # version its role runs (`Lagrange.Engine.Prompt.select/2`); `nil` for a
  # context built without the registry, which runs the shipped text.
  defstruct [
    :run,
    :stage,
    :scope,
    :role_module,
    tools: nil,
    resumed?: false,
    resumed_from: nil,
    fresh?: false,
    profiles: nil,
    prompt: nil,
    reply: nil
  ]

  @type t :: %__MODULE__{
          run: Run.t(),
          stage: Stage.t(),
          scope: Lagrange.Scope.t(),
          role_module: module(),
          tools: String.t() | nil,
          resumed?: boolean(),
          resumed_from: :pause | nil,
          fresh?: boolean(),
          profiles: Lagrange.Engine.Profiles.Context.t() | nil,
          prompt: Lagrange.Engine.Prompt.Selected.t() | nil,
          reply: Lagrange.Engine.Pipeline.Stage.reply() | nil
        }

  @doc """
  Builds a context for one stage of one run.

  Returns `{:error, reason}` from `Lagrange.Scope.for_tenant/2` unchanged -- a
  suspended or missing tenant is refused by name rather than collapsed.
  """
  @spec new(Run.t(), Stage.t(), module()) ::
          {:ok, t()} | {:error, Lagrange.Scope.scope_error()}
  def new(%Run{} = run, %Stage{} = stage, role_module)
      when is_atom(role_module) do
    with {:ok, scope} <- scope_for(run) do
      {:ok,
       with_profiles(%__MODULE__{run: run, stage: stage, scope: scope, role_module: role_module})}
    end
  end

  @doc """
  Reads the profile registry for the stage, once, and picks the prompt
  version its role runs. Every call of the stage resolves from this read,
  so all of them run one version (`agents/FR-280`). An unreadable registry
  runs the shipped defaults (`Loader.context/2`).
  """
  @spec with_profiles(t()) :: t()
  def with_profiles(%__MODULE__{run: run, stage: stage} = context) do
    profiles = Lagrange.Engine.Profiles.Loader.context(run, nil)
    prompt = Lagrange.Engine.Prompt.select(Atom.to_string(stage.role), profiles)
    %{context | profiles: profiles, prompt: prompt}
  end

  @doc """
  Rebuilds the run's scope from the run record.

  The actor is reloaded from the reference admission stored in
  `scope_snapshot["actor"]`, through the configured `AshOban.ActorPersister`
  (`engine/FR-554`). A reference that no longer loads answers
  `{:error, :actor_unavailable}`, never a tenant-only scope. A run with no
  reference, `"platform"` or no persister configured has a `nil` actor.
  """
  @spec scope_for(Run.t()) :: {:ok, Lagrange.Scope.t()} | {:error, term()}
  def scope_for(%Run{} = run) do
    with {:ok, actor} <- actor_from_snapshot(run.scope_snapshot) do
      Lagrange.Scope.for_tenant(run.tenant_id, actor: actor)
    end
  end

  # `scope_for/1` for a step about to run. A run whose actor no longer loads
  # fails here, before any executor runs (`engine/FR-554`), and answers
  # `{:cancel, :actor_unavailable}`.
  @doc false
  @spec step_scope(Run.t()) :: {:ok, Lagrange.Scope.t()} | {:cancel, term()} | {:error, term()}
  def step_scope(%Run{} = run) do
    case scope_for(run) do
      {:error, :actor_unavailable} -> actor_unavailable(run)
      answer -> answer
    end
  end

  @live [:admitted, :running, :awaiting_input, :waiting]

  defp actor_unavailable(run) do
    with {:ok, scope} <- Lagrange.Scope.for_tenant(run.tenant_id) do
      if run.state in @live do
        _ =
          Lagrange.Engine.fail_run(
            run,
            :execution_failed,
            %{
              failed_stage: run.current_stage || run.starting_stage,
              detail: left_done(%{"reason" => "actor_unavailable"}, run)
            },
            scope: scope
          )
      end

      {:cancel, :actor_unavailable}
    end
  end

  # `engine/FR-571`: the finished steps that declare a compensation stay done,
  # since no one may act for the person who left, and the detail names them for
  # a member to undo through `Lagrange.Engine.compensate_run/2`.
  defp left_done(detail, run) do
    case Lagrange.Engine.Flow.Runner.compensable(run) do
      [] ->
        detail

      left ->
        Map.put(
          detail,
          "compensation_pending",
          for({step, _stage} <- left, do: to_string(step.name))
        )
    end
  end

  @doc """
  The language the person who started the run reads the product in, as
  admission recorded it on `scope_snapshot` -- or `nil` for a run admitted
  without one.

  Read off the run for `scope_for/1`'s reason: a stage resumed on another node
  has no ambient person to ask, and the run is what outlives the request.
  """
  @spec locale(t()) :: String.t() | nil
  def locale(%__MODULE__{run: %Run{scope_snapshot: %{"locale" => locale}}})
      when is_binary(locale),
      do: locale

  def locale(%__MODULE__{}), do: nil

  @doc """
  How the stage's role replies (`agents/FR-281`): the context's own
  `reply`, else its pipeline row's.
  """
  @spec reply(t()) :: Lagrange.Engine.Pipeline.Stage.reply()
  def reply(%__MODULE__{reply: reply}) when reply in [:text, :schema], do: reply
  def reply(%__MODULE__{stage: %Stage{} = stage}), do: Lagrange.Engine.Pipeline.reply(stage)
  def reply(%__MODULE__{}), do: :text

  @doc "Replaces the stage row after a write, leaving run and scope alone."
  @spec put_stage(t(), Stage.t()) :: t()
  def put_stage(%__MODULE__{} = context, %Stage{} = stage),
    do: %{context | stage: stage}

  @doc "Replaces the run row after a write, leaving stage and scope alone."
  @spec put_run(t(), Run.t()) :: t()
  def put_run(%__MODULE__{} = context, %Run{} = run),
    do: %{context | run: run}

  @doc """
  Whether the run has left `Run.executing_states/0` since this context
  was built, read from the row.

  Asked before every model call and before a stage continues: a pause or a
  cancel that lands between two calls would otherwise let the next one start
  and spend. `{:halted, {:run_not_executable, id, state}}` is the reason
  `Lagrange.Engine.Workers.StageWorker.quiet_cancel?/1` already treats as a
  quiet stop, so a halted stage records no ending of its own: the pause or
  the cancel already did.

  ⚠️ An unreadable row answers `:live`. A read fault is not a stop, and the
  model call's own failure handling sees the fault if it persists.
  """
  @spec halted(t()) :: :live | {:halted, {:run_not_executable, Ash.UUID.t(), atom()}}
  def halted(%__MODULE__{run: %Run{id: id}}) do
    Run
    |> Ash.Query.filter(id == ^id)
    |> Ash.Query.select([:id, :state])
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %Run{state: state}} ->
        if state in Run.executing_states(),
          do: :live,
          else: {:halted, {:run_not_executable, id, state}}

      _unreadable ->
        :live
    end
  end

  defp actor_from_snapshot(%{"actor" => %{} = stored}) do
    case AshOban.lookup_actor(stored) do
      {:ok, actor} -> {:ok, actor}
      {:error, _unavailable} -> {:error, :actor_unavailable}
    end
  end

  defp actor_from_snapshot(_snapshot), do: {:ok, nil}
end
