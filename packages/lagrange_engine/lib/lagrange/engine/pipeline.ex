defmodule Lagrange.Engine.Pipeline do
  @moduledoc """
  What happens after a stage ends: hand off, loop, complete, or stop
  (`FR-010`-`FR-015`).

  `stages/0` is `FR-010`'s order, with each stage's gate and successor, read
  from the configured pipeline declaration (`agents/FR-392`), whose verifiers
  refuse a build where its stages and roles disagree. `Lagrange.Engine.Gates.role_after/1` delegates to `role_after/1`, so a
  gate resume and a handoff land on the same role.

  ## The handoff

  `handoff_input/2` builds the successor's input, the same for every role:
  `"objective"` (the run's instruction), `"constraints"` and `"plan"` (carried
  forward from the predecessor's input), and `"handoff"` (`"from"`,
  `"stage_id"`, `"output"`).

  ⚠️ `constraints` and `plan` are carried, never dropped: a repairing role may
  be briefed by the judging role a hop after its own steps, and needs both.

  ⚠️ A role reads its predecessor's work through `"handoff"`, never by querying
  for the predecessor's stage, so a replayed stage sees what its attempt saw.

  ## A failed check goes back to the producer

  A blocking `after` check that failed is a repair (`Lagrange.Engine.Checks`):
  the stage the check names goes again, handed what the check carried. The
  loop ends `:verification_exhausted`; `verification_bound/0` refuses a bound
  that is not a positive integer, ending the run `:unexpected_fault`.

  ⚠️ `repair_input/2` adds `"prior"`, the repairing role's previous output read
  off the failed stage's recorded input; without it the repair works on code it
  cannot see.

  ## Directives, and `FR-015`

  ⚠️ A sentence typed in the Studio enters a role's `input` only where
  `Lagrange.Engine.Workers.StageWorker` builds the row, never
  here: `repair_input/2` carries its map forward and would deliver it again.

  ⚠️ `starting_stage` (`Lagrange.Engine.Port.AgentRuns.start_run/3`) is never inferred
  from a project's contents: that would silently skip design a new instruction needs.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Escalation
  alias Lagrange.Engine.Pipeline.Stage
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.RunWorkspace
  alias Lagrange.Engine.Workspace
  alias Lagrange.Engine.StageProducts

  @type pipeline :: Pipelines.pipeline()

  @type next ::
          :complete
          | {:handoff, atom(), map(), pos_integer()}
          | {:gate, atom(), keyword()}
          | {:fail, atom(), map()}

  @doc "A pipeline's declared name, given its name, module or a run (`agents/FR-393`)."
  @spec name(pipeline()) :: atom()
  def name(pipeline), do: Pipelines.name(pipeline)

  @doc """
  The role that follows `role` in its pipeline's order, or `nil` at the end.

  A role with several passes is followed by what its last pass hands to, so
  the planner is followed by the coder, not by itself.
  """
  @spec role_after(atom()) :: atom() | nil
  def role_after(role), do: role_after(owner(role), role)

  @doc "The role that follows `role` in `pipeline`'s order, or `nil` at the end."
  @spec role_after(pipeline(), atom()) :: atom() | nil
  def role_after(pipeline, role) do
    role = pipeline |> stage_at({role, nil}) |> then(&if(&1, do: &1.role, else: role))

    case pipeline |> stages() |> Enum.filter(&(&1.role == role)) |> List.last() do
      %Stage{next: next} -> edge_role(next)
      nil -> nil
    end
  end

  @doc """
  Where a run resumes after `stage`'s gate is decided: the `{role, pass}` its
  row's `next:` names, or `nil` when the row ends the run.

  `stage` is an `Engine.Stage` row or a `{role, pass}` pair.
  """
  @spec step_after(Engine.Stage.t() | {atom(), atom() | nil}) :: {atom(), atom() | nil} | nil
  def step_after(stage), do: step_after(owner(stage), stage)

  @doc "Where a run of `pipeline` resumes after `stage`'s gate is decided; see `step_after/1`."
  @spec step_after(pipeline(), Engine.Stage.t() | {atom(), atom() | nil}) ::
          {atom(), atom() | nil} | nil
  def step_after(pipeline, stage) do
    case stage_at(pipeline, stage) do
      %Stage{next: {:role, role}} -> {role, nil}
      %Stage{next: {:role, role, pass}} -> {role, pass}
      _no_stage_or_no_successor -> nil
    end
  end

  @doc "The stage row that follows `stage` in the run's or pipeline's order, or `nil`."
  @spec next_stage(pipeline(), Stage.t()) :: Stage.t() | nil
  def next_stage(pipeline, %Stage{} = stage) do
    case step_after(pipeline, {stage.role, stage.pass}) do
      nil -> nil
      step -> stage_at(pipeline, step)
    end
  end

  defp edge_role({:role, role}), do: role
  defp edge_role({:role, role, _pass}), do: role
  defp edge_role(_complete_or_loop), do: nil

  @doc "The default pipeline's stages, in run order."
  @spec stages() :: [Stage.t()]
  def stages, do: Pipelines.stages()

  @doc "A pipeline's stages, in run order; `pipeline` is a name, a module or a run."
  @spec stages(pipeline()) :: [Stage.t()]
  def stages(pipeline), do: Pipelines.stages(pipeline)

  @doc "The default pipeline's first stage."
  @spec head() :: Stage.t()
  def head, do: head(Pipelines.default())

  @doc "A pipeline's first stage: where a run starts unless it is told to start later."
  @spec head(pipeline()) :: Stage.t()
  def head(pipeline), do: pipeline |> stages() |> hd()

  @doc "The role a run of `pipeline` on `route` starts at, or `nil` for a parked or foreign route."
  @spec starting_stage(pipeline(), atom()) :: atom() | nil
  def starting_stage(pipeline, route) do
    case Map.get(Pipelines.routes(pipeline), route) do
      {role, _pass} -> role
      role when is_atom(role) -> role
    end
  end

  @doc "A pipeline's retired stages, each with the stage it reads as (`agents/FR-395`)."
  @spec retired_stages(pipeline()) :: [{atom(), atom()}]
  def retired_stages(pipeline), do: pipeline |> Pipelines.retired_stages() |> Enum.to_list()

  @doc "The roles a pipeline's stages run, in run order."
  @spec role_names(pipeline()) :: [atom()]
  def role_names(pipeline), do: Pipelines.table!(pipeline).roles

  @doc "The gate kinds a pipeline declares."
  @spec gate_kinds(pipeline()) :: [atom()]
  def gate_kinds(pipeline), do: Pipelines.table!(pipeline).gates

  @doc "A pipeline's stage slots and whether its runs take a tenant slot (`agents/FR-397`)."
  @spec capacity(pipeline()) :: %{stage_cap: pos_integer(), holds_tenant_slot?: boolean()}
  def capacity(pipeline), do: Pipelines.capacity(pipeline)

  @doc "The profile subjects a pipeline's roles declare (`agents/FR-432`)."
  @spec subjects(pipeline()) :: [String.t()]
  def subjects(pipeline), do: Pipelines.subjects(pipeline)

  @doc "The routes a pipeline owns."
  @spec route_names(pipeline()) :: [atom()]
  def route_names(pipeline), do: pipeline |> Pipelines.routes() |> Map.keys() |> Enum.sort()

  @doc """
  What must hold before `role`'s stage may begin.

  Each name is a check of the pipeline, judged by `Lagrange.Engine.Checks.before/3`
  ahead of the stage row. The pipeline says which stages claim them and
  nothing more.
  """
  @spec preconditions(atom() | Engine.Stage.t() | {atom(), atom() | nil}) :: [atom()]
  def preconditions(role), do: preconditions(owner(role), role)

  @doc "What must hold before `stage` of `pipeline` may begin; see `preconditions/1`."
  @spec preconditions(pipeline(), atom() | Engine.Stage.t() | {atom(), atom() | nil}) :: [atom()]
  def preconditions(pipeline, stage) do
    case stage_at(pipeline, stage) do
      %Stage{preconditions: preconditions} -> preconditions
      nil -> []
    end
  end

  @doc "What must run before `stage` of `pipeline` begins."
  @spec preflight(pipeline(), atom() | Engine.Stage.t() | {atom(), atom() | nil}) ::
          [Stage.preflight()]
  def preflight(pipeline, stage) do
    case stage_at(pipeline, stage) do
      %Stage{preflight: preflight} -> preflight
      nil -> []
    end
  end

  @doc "What the platform does with `role`'s finished output. Never gates."
  @spec effects(atom() | Engine.Stage.t()) :: [Stage.effect()]
  def effects(role) do
    case stage_for(role) do
      %Stage{effects: effects} -> effects
      nil -> []
    end
  end

  @doc "How `stage`'s role replies (`agents/FR-281`); `:text` off the pipeline."
  @spec reply(atom() | {atom(), atom() | nil} | Engine.Stage.t()) :: Stage.reply()
  def reply(stage) do
    case stage_for(stage) do
      %Stage{reply: reply} -> reply
      nil -> :text
    end
  end

  @doc """
  Who decides whether `role`'s gate may open, or `nil` when it always may.
  """
  @spec guard(atom() | Engine.Stage.t()) :: Stage.guard() | nil
  def guard(role) do
    case stage_for(role) do
      %Stage{guard: guard} -> guard
      nil -> nil
    end
  end

  @doc """
  Opens `stage`'s gate of `kind`: through the row's `opener:` when it names
  one, and `Lagrange.Engine.Gates.open/3` otherwise.
  """
  @spec open_gate(Engine.Stage.t(), atom(), keyword()) :: {:ok, term()} | {:error, term()}
  def open_gate(%Engine.Stage{} = stage, kind, opts) do
    case stage_for(stage) do
      %Stage{opener: {module, function}} -> apply(module, function, [stage, opts])
      _gates_open -> Lagrange.Engine.Gates.open(stage, kind, opts)
    end
  end

  @doc """
  Who decides whether `role`'s failed stage still opens its gate, or `nil`
  when a failure always ends the run.
  """
  @spec salvage(atom() | Engine.Stage.t()) :: Stage.salvage() | nil
  def salvage(role) do
    case stage_for(role) do
      %Stage{salvage: salvage} -> salvage
      nil -> nil
    end
  end

  @doc "The `{role, pass}` steps whose row declares `precondition`, in order."
  @spec steps_requiring(atom()) :: [{atom(), atom() | nil}]
  def steps_requiring(precondition) do
    for %Stage{role: role, pass: pass} = row <- stages(),
        precondition in row.preconditions,
        do: {role, pass}
  end

  @doc """
  The row a stage runs, or `nil` for a role no pipeline carries, read from the
  pipeline that declares the role.

  Takes a `Engine.Stage`, a `{role, pass}` pair or a role. A role alone, or a
  `nil` pass, is the role's unnamed pass (`first_pass/1`). A retired role's
  row reads as the pass its declaration names, and a retired stage's as the
  stage it reads as.
  """
  @spec stage_for(Engine.Stage.t() | {atom(), atom() | nil} | atom()) :: Stage.t() | nil
  def stage_for(stage), do: stage_at(owner(stage), stage)

  @doc """
  Whether `stage` is the design phase's row: the one holding a gate declared
  with `map: true`, under which the mapped items' work is recorded.
  """
  @spec design_phase?(Engine.Stage.t() | {atom(), atom() | nil}) :: boolean()
  def design_phase?(stage) do
    case stage_for(stage) do
      %Stage{gate: gate} when not is_nil(gate) -> gate in Pipelines.map_gates(owner(stage))
      _other -> false
    end
  end

  @doc """
  The `{role, pass}` of the design phase's row; see `design_phase?/1`.
  """
  @spec design_phase() :: {atom(), atom() | nil}
  def design_phase do
    gates = Pipelines.map_gates(Pipelines.configured())
    %Stage{role: role, pass: pass} = Enum.find(stages(), &(&1.gate in gates))
    {role, pass}
  end

  @doc "The row of `role`'s `pass`; see `stage_for/1`."
  @spec stage_for(atom(), atom() | nil) :: Stage.t() | nil
  def stage_for(role, pass), do: stage_at(owner(role), {role, pass})

  @doc """
  The row of `pipeline` a stage runs, or `nil` when the pipeline carries none.
  A retired role reads as its declared pass and a retired stage as the stage
  it reads as (`agents/FR-395`), so a stored value is never rewritten.
  """
  @spec stage_at(pipeline(), Engine.Stage.t() | {atom(), atom() | nil} | atom()) ::
          Stage.t() | nil
  def stage_at(pipeline, %Engine.Stage{role: role} = stage),
    do: stage_at(pipeline, {role, Map.get(stage, :pass)})

  def stage_at(pipeline, role) when is_atom(role), do: stage_at(pipeline, {role, nil})

  def stage_at(pipeline, {role, pass}),
    do: row(stages(pipeline), Pipelines.retired_stages(pipeline), role, pass, 0)

  defp row(_stages, _retired, _role, _pass, depth) when depth > 16, do: nil

  defp row(stages, retired, role, pass, depth) when is_map_key(retired, role),
    do: row(stages, retired, Map.fetch!(retired, role), pass, depth + 1)

  defp row(stages, retired, role, pass, depth) do
    case Map.fetch(Pipelines.retired(), role) do
      {:ok, {reads_as, retired_pass}} ->
        row(stages, retired, reads_as, pass || retired_pass, depth + 1)

      :error ->
        live_row(stages, role, pass)
    end
  end

  defp live_row(stages, role, nil) do
    case Map.fetch(Pipelines.unnamed_passes(), role) do
      {:ok, pass} -> Enum.find(stages, &(&1.role == role and &1.pass == pass))
      :error -> Enum.find(stages, &(&1.role == role))
    end
  end

  defp live_row(stages, role, pass),
    do: Enum.find(stages, &(&1.role == role and &1.pass == pass))

  defp owner(%Engine.Stage{role: role}), do: Pipelines.owner(role)
  defp owner({role, _pass}), do: Pipelines.owner(role)
  defp owner(role) when is_atom(role), do: Pipelines.owner(role)

  @doc """
  The module whose question `stage` parked on when `kind` is that question's
  gate, or `nil`: deciding such a gate resumes `stage`'s own pass.
  """
  @spec asks(Engine.Stage.t(), atom()) :: module() | nil
  def asks(%Engine.Stage{} = stage, kind), do: asks(owner(stage), stage, kind)

  @doc "The module `stage` of `pipeline` parked on for `kind`; see `asks/2`."
  @spec asks(pipeline(), Engine.Stage.t(), atom()) :: module() | nil
  def asks(pipeline, %Engine.Stage{} = stage, kind) do
    case stage_at(pipeline, stage) do
      %Stage{asks: asks} when not is_nil(asks) -> if asks.kind() == kind, do: asks
      _row -> nil
    end
  end

  @doc """
  The pass a stage or job of `role` that names none runs: the planner's
  its declared unnamed pass; a retired role's declared pass; the first row's
  otherwise, `nil` for a role with one row.
  """
  @spec first_pass(atom()) :: atom() | nil
  def first_pass(role) do
    case Map.fetch(Pipelines.retired(), role) do
      {:ok, {_reads_as, pass}} -> pass
      :error -> live_first_pass(role)
    end
  end

  defp live_first_pass(role) do
    case stage_for(role, nil) do
      %Stage{pass: pass} -> pass
      nil -> nil
    end
  end

  @doc """
  What the run does now that `stage` has finished successfully.

  Only called for a stage whose outcome is `:ok`. A stage that failed is
  `FR-013`'s case and does not reach here -- see
  `Lagrange.Engine.Workers.StageWorker`, which stops the run at the failing stage
  rather than asking this module what comes next. That separation is the
  requirement: a pipeline that consulted its own successor table after a
  failure is one edit away from continuing past one.
  """
  @spec after_stage(Run.t(), Engine.Stage.t()) :: next()
  # A role does what its row in the run's pipeline says. A declared gate wins
  # over a handoff, and a stage whose `next:` is not another role ends the run.
  def after_stage(%Run{} = run, %Engine.Stage{} = finished) do
    case stage_at(run, finished) do
      %Stage{asks: asks} = row when not is_nil(asks) ->
        if asks.ask?(finished),
          do: {:gate, asks.kind(), [awaited: %{"stage_id" => finished.id}]},
          else: after_row(run, finished, row)

      row ->
        after_row(run, finished, row)
    end
  end

  defp after_row(run, finished, row) do
    case row do
      %Stage{gate: gate} when not is_nil(gate) ->
        {:gate, gate, [awaited: %{"stage_id" => finished.id}]}

      %Stage{next: {:role, role}} ->
        {:handoff, role, handoff_input(run, finished), finished.attempt}

      # ⚠️ A pass of a role is reached through its predecessor's gate
      # (`step_after/1`), never by a handoff: every row whose `next:` names a
      # pass declares a `gate:`, which the clause above takes first.

      # `:complete`, or a role the pipeline does not carry -- which the
      # compile-time check above makes unreachable for any enum value, and
      # which stays here for a role that is not one.
      _complete_or_unknown ->
        :complete
    end
  end

  @doc """
  What the run does now that `stage` has finished and its checks went on:
  `after_stage/2`, the handoff given what the checks carried.

  A check's `carried` value rides the successor's input under the check's
  name; a gate or the end of the run has no input to carry it.
  """
  @spec after_stage(Run.t(), Engine.Stage.t(), %{String.t() => term()}) :: next()
  def after_stage(%Run{} = run, %Engine.Stage{} = stage, carried) when is_map(carried) do
    case after_stage(run, stage) do
      {:handoff, role, input, attempt} -> {:handoff, role, Map.merge(input, carried), attempt}
      other -> other
    end
  end

  @doc """
  What the run does with the route `Lagrange.Engine.Checks.route/5` chose for
  `stage`'s `after` checks; `failures` is what the run records when the
  repair bound is spent.
  """
  @spec follow(Run.t(), Engine.Stage.t(), Lagrange.Engine.Checks.routed(), [term()]) :: next()
  def follow(run, stage, {:go_on, carried}, _failures), do: after_stage(run, stage, carried)

  def follow(run, stage, {:repair, step, carried}, failures),
    do: repair(run, stage, step, carried, failures)

  def follow(_run, _stage, {:end, cause}, _failures), do: {:fail, cause, %{}}

  def follow(_run, stage, {:hold, gate}, _failures),
    do: {:gate, gate, [awaited: %{"stage_id" => stage.id}]}

  @doc """
  The successor's recorded input. See the moduledoc on its shape.
  """
  @spec handoff_input(Run.t(), Engine.Stage.t()) :: map()
  def handoff_input(%Run{} = run, %Engine.Stage{} = stage) do
    stage
    |> conversation()
    |> Map.merge(design_issues(stage))
    |> Map.merge(healed_round_trips(stage))
    |> Map.merge(carried_escalated_rounds(stage))
    |> Map.merge(carried_forgiven_rounds(stage))
    |> Map.merge(direction(stage))
    |> Map.merge(consumed_artifacts(run, stage))
    |> Enum.into(%{
      "objective" => run.instruction,
      "constraints" => constraints(stage),
      "plan" => plan(stage),
      "handoff" => %{
        "from" => to_string(stage.role),
        "stage_id" => stage.id,
        "attempt" => stage.attempt,
        "output" => StageProducts.get(stage, :output) || %{}
      }
    })
  end

  @carried [
    %{key: "objective", producer: :engine, by: "the run's instruction", carriers: [:handoff]},
    %{key: "constraints", producer: :engine, by: "the run's start", carriers: [:handoff]},
    %{key: "plan", producer: :repairer, from: "steps", carriers: [:handoff, :repair]},
    %{key: "handoff", producer: :predecessor, from: "output", carriers: [:handoff]},
    %{key: "conversation", producer: :engine, by: "earlier runs", carriers: [:handoff]},
    %{key: "design_issues", producer: :engine, by: "the design gate", carriers: [:handoff]},
    %{key: "direction", producer: :engine, by: "the design gate", carriers: [:handoff]},
    %{key: "materialized_design", producer: :engine, by: "the design gate", carriers: []},
    %{key: "healed_round_trips", producer: :engine, by: "repairs", carriers: [:handoff]},
    %{key: "prior", producer: :repairer, from: "output", carriers: [:repair]},
    %{key: "proof", producer: :engine, by: "the proof check", carriers: [:repair]},
    %{key: "acceptance", producer: :engine, by: "the project plan", carriers: []},
    %{key: "directives", producer: :person, by: "the Studio", carriers: []},
    %{key: "artifacts", producer: :engine, by: "the artifacts recorded", carriers: [:handoff]}
  ]

  @doc """
  The role a failed check hands the run back to, unless the check names
  another: the role declaring `workspace: :writes`.
  """
  @spec repairs_to(Pipelines.pipeline() | nil) :: atom() | nil
  def repairs_to(pipeline \\ Pipelines.configured()),
    do: Pipelines.role_where(pipeline, :workspace, :writes)

  @doc """
  Every stage-input key, with its producer and carriers (`agents/FR-278`);
  a key the repairing role produces names it.
  """
  @spec carried() :: [map()]
  def carried do
    repairer = repairs_to()

    for entry <- @carried do
      if entry.producer == :repairer, do: %{entry | producer: repairer}, else: entry
    end
  end

  @doc "The output keys of `role` the platform itself reads, with the reader."
  @spec engine_reads(atom()) :: [{String.t(), String.t()}]
  def engine_reads(role) do
    pipeline = Pipelines.configured()

    declared =
      if Code.ensure_loaded?(pipeline) and function_exported?(pipeline, :platform_reads, 1),
        do: pipeline.platform_reads(role),
        else: []

    declared
  end

  # Carried like `constraints`, and absent rather than empty
  # for a run with no earlier runs, so a first run's input is unchanged.
  defp conversation(%Engine.Stage{input: %{"conversation" => [_ | _] = conversation}}),
    do: %{"conversation" => conversation}

  defp conversation(%Engine.Stage{}), do: %{}

  # What the design handoff read past, carried from the
  # stage the gate resumed to every later one, so the Coder is told it too.
  # Absent rather than empty, like `conversation/1`.
  defp design_issues(%Engine.Stage{input: %{"design_issues" => [_ | _] = issues}}),
    do: %{"design_issues" => issues}

  defp design_issues(%Engine.Stage{}), do: %{}

  # The chosen design's direction (`agents/FR-288`), lifted by the
  # product's `resumed_input/3` on the design gate's resume and carried to every
  # later build stage. Absent rather than empty, like `design_issues/1`.
  defp direction(%Engine.Stage{input: %{"direction" => %{} = direction}}),
    do: %{"direction" => direction}

  defp direction(%Engine.Stage{}), do: %{}

  # `engine/FR-401/S4`: the ids of what the successor consumes, absent when none.
  defp consumed_artifacts(run, stage) do
    successor =
      case stage_at(run, stage) do
        %Stage{next: {:role, role}} -> stage_at(run, {role, nil})
        %Stage{next: {:role, role, pass}} -> stage_at(run, {role, pass})
        _other -> nil
      end

    case Lagrange.Engine.Artifacts.consumed(run, successor) do
      empty when map_size(empty) == 0 -> %{}
      ids -> %{"artifacts" => ids}
    end
  end

  # `004-FR-069`. Carried like `conversation/1`, and absent rather than zero for
  # a run that has never healed, so an untouched project's input is unchanged.
  defp healed_round_trips(%Engine.Stage{input: %{"healed_round_trips" => count}})
       when is_integer(count) and count > 0,
       do: %{"healed_round_trips" => count}

  defp healed_round_trips(%Engine.Stage{}), do: %{}

  defp carried_escalated_rounds(stage) do
    case escalated_rounds(stage) do
      0 -> %{}
      count -> %{"escalated_rounds" => count}
    end
  end

  @doc """
  The repair round-trip bound, 3 unless

      config :lagrange_engine, Lagrange.Engine.Pipeline, verification_bound: 5

  sets another. Refuses a value that is not a positive integer.
  """
  @spec verification_bound() :: {:ok, pos_integer()} | {:error, :verification_bound_unconfigured}
  def verification_bound do
    :lagrange_engine
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:verification_bound, 3)
    |> case do
      bound when is_integer(bound) and bound > 0 -> {:ok, bound}
      _nonsense -> {:error, :verification_bound_unconfigured}
    end
  end

  @doc """
  How many times one stage may be continued, 10 unless

      config :lagrange_engine, Lagrange.Engine.Pipeline, continuation_bound: 20

  sets another. Refuses a value that is not a positive integer.

  ⚠️ Beside the verification bound and NOT derived from it. They count
  different things: a verification round trip is two roles disagreeing about
  whether the work is right, while a continuation is one role that has not
  finished yet. Deriving either from the other would make raising the
  allowance for a large build also widen the window in which a broken artifact
  keeps being repaired.
  """
  @spec continuation_bound() :: {:ok, pos_integer()} | {:error, :continuation_bound_unconfigured}
  def continuation_bound do
    :lagrange_engine
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:continuation_bound, 10)
    |> case do
      bound when is_integer(bound) and bound > 0 -> {:ok, bound}
      _nonsense -> {:error, :continuation_bound_unconfigured}
    end
  end

  @doc """
  Whether the configured `continuation_probe` reports `run`'s application
  down (`agents/FR-1950`):

      config :lagrange_engine, Lagrange.Engine.Pipeline, continuation_probe: MyApp.Probe

  names a module implementing `Lagrange.Engine.ContinuationProbe`. `false`
  with no probe, and when the probe raises or answers anything but `true`.
  """
  @spec app_down?(term()) :: boolean()
  def app_down?(run) do
    case Keyword.get(settings(), :continuation_probe) do
      nil -> false
      probe -> probe.app_down?(run) == true
    end
  rescue
    _ -> false
  end

  @doc """
  The delay in ms before continuation `n` (1 for the first): the
  `continuation_delay_ms` setting doubled per earlier continuation and capped
  by `continuation_delay_cap_ms`; 0 when no delay is set (`agents/FR-1950`).
  """
  @spec continuation_delay_ms(pos_integer()) :: non_neg_integer()
  def continuation_delay_ms(n) do
    env = settings()

    case Keyword.get(env, :continuation_delay_ms, 0) do
      first when is_integer(first) and first > 0 ->
        delay = first * Integer.pow(2, max(n - 1, 0))

        case Keyword.get(env, :continuation_delay_cap_ms) do
          cap when is_integer(cap) and cap >= 0 -> min(delay, cap)
          _ -> delay
        end

      _ ->
        0
    end
  end

  defp settings, do: Lagrange.Config.get_env(:lagrange_engine, __MODULE__, [])

  # --- internals -------------------------------------------------------------

  # The round trip is counted on the failed stage's attempt, which is the same
  # number as the producer's: a handoff carries its attempt forward unchanged,
  # and only this clause increments it. The bound counts in round trips, and
  # this is what makes that count a column rather than an inference over the
  # stage rows. A repair from the producer's own stage is the same counter.
  @doc """
  The repair of `step`: the producer handed `carried` beside the failed
  stage's own input, and `failures` as text under `"sent_back_failures"`,
  one round trip counted, until the bound is spent.
  """
  @spec repair(Run.t(), Engine.Stage.t(), {atom(), atom() | nil}, map(), [term()]) :: next()
  def repair(run, %Engine.Stage{} = stage, {role, _pass}, carried, failures) do
    healed = healed(run, stage)
    escalated = escalated_rounds(stage)
    forgiven = forgiven_rounds(stage)

    case verification_bound() do
      {:ok, bound} when stage.attempt - healed - escalated - forgiven < bound ->
        input =
          run
          |> repair_input(stage)
          |> Map.merge(Map.take(stage.input || %{}, check_keys()))
          |> Map.merge(carried)
          |> put_healed(healed)
          |> put_sent_back(failures)

        {role, input} =
          send_back_to(
            run,
            stage,
            stage.attempt - healed - escalated - forgiven,
            role,
            carried,
            input
          )

        {:handoff, role, input, stage.attempt + 1}

      {:ok, bound} ->
        spent(run, stage, %{
          round_trips: stage.attempt - healed,
          bound: bound,
          failures: failures,
          verdict: carried,
          forgiven: stage.attempt - healed - escalated
        })

      {:error, reason} ->
        # A platform misconfiguration, not a judgment about the artifact. The
        # run must not be recorded as having failed verification when what
        # actually happened is that nobody said how many attempts it gets.
        {:fail, :unexpected_fault, %{reason: reason, owner: "008-FR-030"}}
    end
  end

  # `engine/FR-561`: a spent bound fails the run, or parks it on a
  # `:bound_spent` gate carrying the last verdict when the flow declares
  # `on_bound: :park`. `"forgiven_rounds"` is every round counted so far, so
  # the step the gate reruns starts a fresh bound.
  defp spent(run, stage, spent) do
    case Lagrange.Engine.Pipeline.Info.on_bound(Pipelines.for_run(run)) do
      :park ->
        {:gate, :bound_spent,
         [
           awaited: %{
             "stage_id" => stage.id,
             "verdict" => spent.verdict,
             "failures" => Enum.map(spent.failures, &failure_text/1),
             "round_trips" => spent.round_trips,
             "bound" => spent.bound,
             "forgiven_rounds" => spent.forgiven
           }
         ]}

      :fail ->
        {:fail, :verification_exhausted, Map.take(spent, [:round_trips, :bound, :failures])}
    end
  end

  # `input` with the rounds a `:bound_spent` gate forgave (`engine/FR-561`),
  # so the step its decision reruns starts a fresh bound; unchanged for any
  # other gate.
  @doc false
  @spec fresh_bound(map(), Lagrange.Engine.Gate.t()) :: map()
  def fresh_bound(input, %{kind: :bound_spent, awaited: %{"forgiven_rounds" => rounds}})
      when is_integer(rounds),
      do: Map.put(input, "forgiven_rounds", rounds)

  def fresh_bound(input, _gate), do: input

  # `input` of `stage`, relaunched by a person resuming it, with every round
  # counted before it forgiven, so the step starts a fresh bound
  # (`engine/FR-561`).
  @doc false
  @spec resumed_bound(map(), Engine.Stage.t()) :: map()
  def resumed_bound(input, %Engine.Stage{attempt: attempt} = stage) do
    healed = Map.get(healed_round_trips(stage), "healed_round_trips", 0)

    case attempt - 1 - healed - escalated_rounds(stage) do
      rounds when rounds > 0 -> Map.put(input, "forgiven_rounds", rounds)
      _none -> input
    end
  end

  defp forgiven_rounds(%Engine.Stage{input: %{"forgiven_rounds" => rounds}})
       when is_integer(rounds),
       do: rounds

  defp forgiven_rounds(%Engine.Stage{}), do: 0

  defp carried_forgiven_rounds(stage) do
    case forgiven_rounds(stage) do
      0 -> %{}
      rounds -> %{"forgiven_rounds" => rounds}
    end
  end

  defp put_sent_back(input, []), do: input

  defp put_sent_back(input, failures),
    do: Map.put(input, "sent_back_failures", Enum.map(failures, &failure_text/1))

  defp failure_text(failure) when is_binary(failure), do: failure
  defp failure_text(failure), do: inspect(failure)

  defp check_keys do
    for check <- Lagrange.Engine.Pipeline.Info.checks(Lagrange.Engine.Pipelines.configured()),
        do: Atom.to_string(check.name)
  end

  # `agents/FR-289`: the second send-back of a run whose route starts at the
  # repairing role starts the next round at the step it `escalates_to`.
  # `agents/FR-336`: so does a check's repeated failure, uncounted.
  defp send_back_to(run, stage, round, role, carried, input) do
    case Escalation.at_send_back(run, stage, round, carried) do
      {:escalate, %{"uncounted" => true}} = escalation ->
        _run = Escalation.record(run, escalation, authorize?: false)
        {escalation_role(run), Map.put(input, "escalated_rounds", escalated_rounds(stage) + 1)}

      {:escalate, _trigger} = escalation ->
        _run = Escalation.record(run, escalation, authorize?: false)
        {escalation_role(run), input}

      :proceed ->
        {role, input}
    end
  end

  @doc """
  The hand-off of a stage whose plan escalated (`agents/FR-289`): the step
  its role `escalates_to`, given the plan's `draft_keys` as `"draft"`, on the
  next attempt. That round is not
  counted against the verification bound.
  """
  @spec escalate(Run.t(), Engine.Stage.t()) :: next()
  def escalate(%Run{} = run, %Engine.Stage{} = stage) do
    {target, _pass} = Pipelines.capability(run, stage.role, :escalates_to)

    input =
      run
      |> handoff_input(stage)
      |> Map.put(
        "draft",
        Map.take(
          StageProducts.get(stage, :plan) || %{},
          Pipelines.capability(run, stage.role, :draft_keys)
        )
      )
      |> Map.put("escalated_rounds", escalated_rounds(stage) + 1)

    {:handoff, target, input, stage.attempt + 1}
  end

  defp escalation_role(run) do
    {target, _pass} = Pipelines.capability(run, repairs_to(run), :escalates_to)
    target
  end

  defp escalated_rounds(%Engine.Stage{input: %{"escalated_rounds" => count}})
       when is_integer(count),
       do: count

  defp escalated_rounds(%Engine.Stage{}), do: 0

  # `004-FR-069`: a round trip spent healing a failure a PERSON's edit caused is
  # given back by lowering the number the bound is measured against, at most
  # once per run, or healing every failure would remove the bound. `attempt`
  # still increments: `Engine.Stage`'s `:one_attempt_per_role` identity would
  # reject a repair on the same number.
  #
  # ⚠️ Attribution reads the workspace history (`Workspace.person_ranges/2`),
  # never the verifier's prose, which the model could word either way.
  defp healed(run, %Engine.Stage{} = stage) do
    already = Map.get(healed_round_trips(stage), "healed_round_trips", 0)

    if already == 0 and attributable?(run) do
      1
    else
      already
    end
  end

  defp attributable?(%Run{} = run) do
    with root when is_binary(root) <- RunWorkspace.path(run),
         {:ok, paths} <- Workspace.person_paths(root) do
      Enum.any?(paths, &person_lines?(root, &1))
    else
      _unreadable -> false
    end
  end

  defp person_lines?(root, path) do
    match?({:ok, [_ | _]}, Workspace.person_ranges(root, path)) and
      match?({:ok, _contents}, Workspace.read(Path.join(root, path)))
  end

  defp put_healed(input, 0), do: input
  defp put_healed(input, healed), do: Map.put(input, "healed_round_trips", healed)

  # The producer's second brief: everything a handoff carries, plus the artifact
  # the verdict was about. `prior` is read off the failed stage's own recorded
  # input -- the Coder's output as it was handed on -- so a replay of this
  # stage sees the same files the original attempt saw.
  defp repair_input(%Run{} = run, %Engine.Stage{} = failed) do
    run
    |> handoff_input(failed)
    |> Map.put("prior", prior(failed))
  end

  defp prior(%Engine.Stage{} = stage) do
    case StageProducts.get(stage, :output) do
      %{} = output -> if writes?(stage), do: output, else: handed_on(stage)
      _none -> handed_on(stage)
    end
  end

  defp handed_on(%Engine.Stage{input: %{"handoff" => %{"output" => output}}})
       when is_map(output),
       do: output

  defp handed_on(%Engine.Stage{}), do: %{}

  defp plan(%Engine.Stage{} = stage) do
    case StageProducts.get(stage, :plan) do
      %{"steps" => [_ | _] = steps} -> if writes?(stage), do: steps, else: planned(stage)
      _none -> planned(stage)
    end
  end

  defp planned(%Engine.Stage{input: %{"plan" => [_ | _] = steps}}), do: steps
  defp planned(%Engine.Stage{}), do: []

  defp writes?(%Engine.Stage{role: role}),
    do: Pipelines.capability(Pipelines.owner(role), role, :workspace) == :writes

  defp constraints(%Engine.Stage{input: %{"constraints" => [_ | _] = constraints}}),
    do: constraints

  defp constraints(%Engine.Stage{}), do: []
end
