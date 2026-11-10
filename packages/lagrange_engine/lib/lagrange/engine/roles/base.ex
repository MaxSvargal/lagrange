defmodule Lagrange.Engine.Roles.Base do
  @moduledoc """
  The order a role implementing `Lagrange.Engine.Roles.Role` is allowed to work
  in, and the body its `use` injects. `advance/1` alone decides what runs
  next.

  `execute_stage/1` is public so the illegal transition can be attempted, not
  merely observed absent: it reads the persisted stage row and refuses by name.

  - `:self_check_failed` is the role's own refusal.
  - `:plan_missing` and `:self_check_missing` mean the driver was bypassed; the
    worker maps them to `:unexpected_fault`.
  - `:invocation_in_flight` is nobody's mistake: the run's agent home is held by
    a first attempt that is succeeding, so the worker snoozes.

  What is already recorded is not redone: `advance/1` skips the plan, the
  self-check and execution when the stage's plan artifact, its `self_check`
  and its `outcome` are recorded (see `Lagrange.Engine.Stage`). Re-planning would be
  invisible and cost money.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine
  alias Lagrange.Engine.Escalation
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model
  alias Lagrange.Engine.Roles.Model.HarnessAccount
  alias Lagrange.Engine.Roles.OutputContract
  alias Lagrange.Engine.Roles.Reask
  alias Lagrange.Engine.Roles.Reply
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts
  alias Lagrange.Engine.Size
  alias Lagrange.Engine.Suggestions

  alias Lagrange.Engine.Roles.Role

  @doc """
  What every role module shares, injected rather than written four times.

  Injects `@behaviour` and `role/0` (the name is stated once, and
  the pipeline declaration's verifiers grade it against its stages at compile
  time), `objective/1` and `constraints/1` (read with string keys,
  since the stage's `input` is a `:map` column), `ask/5` with the role's
  bound applied, and `decide/2` accepting the reply unchanged.

  ⚠️ **No `plan/2`, no `execute/3`, not even a default that refuses.** An
  unimplemented role is a missing key in `@roles`: an injected default is a stub
  someone fills in with something plausible.

  Public rather than private: an injected private function a role does not call
  is an "unused" warning, and warnings are errors here.
  """
  defmacro __using__(opts) do
    injection(opts)
  end

  @doc """
  Asks the model for one phase and reads the reply against that phase's contract.

  ⚠️ A refusal is not the role's failure: collapsing `:invocation_in_flight`
  into `:execution_failed` ends runs whose invocations are succeeding. `with`
  passes `{:refused, _}` and `{:error, _}` through untouched.

  `{:unreadable, reason, text}` rather than `{:error, reason}` because the raw
  text is what the role attaches to its own refusal detail.

  `launch` options win over the stage's own, such as `resume_session_id:`.
  """
  @spec completion(Context.t(), :plan | :execute, String.t(), OutputContract.t(), keyword()) ::
          {:ok, map()} | {:unreadable, term(), String.t()} | {:refused, term()} | {:error, term()}
  def completion(%Context{} = context, phase, prompt, %OutputContract{} = contract, launch \\ [])
      when phase in [:plan, :execute] do
    opts = Keyword.merge(launch(Context.reply(context), contract), launch)

    case Model.complete(context, phase, prompt, opts) do
      {:ok, %{structured_output: output}} when is_map(output) ->
        case unwritten(phase, output) || OutputContract.read(contract, output) do
          :unwritten -> {:unreadable, :no_structured_output, Jason.encode!(output)}
          {:ok, read} -> {:ok, suggested(context, phase, contract, read)}
          {:error, reason} -> {:unreadable, reason, Jason.encode!(output)}
        end

      {:ok, %{text: text}} ->
        {:unreadable, :no_structured_output, text}

      {:ok, text} ->
        case OutputContract.read(contract, text) do
          {:ok, output} -> {:ok, suggested(context, phase, contract, output)}
          {:error, reason} -> {:unreadable, reason, text}
        end

      # A run that stopped ends the stage by the quiet stop a killed stage
      # takes: `StageWorker.quiet_cancel?/1` records
      # nothing against the role, and the pause or cancel is the run's record.
      {:stopped, state} ->
        exit({:shutdown, {:run_not_executable, context.run.id, state}})

      other ->
        other
    end
  end

  defp unwritten(:plan, output) do
    if Enum.all?(Map.values(output), &(&1 in [nil, "", [], %{}])), do: :unwritten
  end

  defp unwritten(:execute, _output), do: nil

  defp launch(:schema, contract),
    do: [reply: :structured, json_schema: OutputContract.json_schema(contract)]

  defp launch(:text, _contract), do: [reply: :structured]

  defp suggested(context, :execute, contract, output) do
    if "suggestions" in OutputContract.names(contract) do
      :ok = Suggestions.record(context, output)
      Map.delete(output, "suggestions")
    else
      output
    end
  end

  defp suggested(_context, :plan, _contract, output), do: output

  @doc """
  Asks the model for one phase, and asks again -- up to `bound` times -- while
  the reply cannot be read or `check` asks for more.

  The one ask-and-re-ask loop every role shares. It returns the last attempt's
  `completion/4` outcome as it came, and the caller maps that to what it settles on.

  Options:

    * `bound:` -- attempts in all (default 2, the `use` default; the injected
      `ask/5` passes the role's own).
    * `check:` -- `fn reply -> :ok | {:reask, prompt} end`, run on a reply that
      read. `{:reask, prompt}` spends another attempt on `prompt`
      (default: always `:ok`).
    * `reask:` -- `fn prompt, reason, text -> {:reask, prompt} | :settled end`,
      run on a reply that did not read. The default appends the shared note,
      and settles on `{:missing, key}`: a reply read and refused is not asked
      about again. For a schema role (`agents/FR-281`) it runs only when the
      result carried no structured output.
    * `launch:` -- options for every attempt's model call, as `completion/5`'s
      (default: none).

  Both callbacks are handed the role's own prompt rather than the previous
  re-ask, so a later attempt does not read a note twice.
  """
  @spec ask(Context.t(), :plan | :execute, String.t(), OutputContract.t(), keyword()) ::
          {:ok, map()} | {:unreadable, term(), String.t()} | {:refused, term()} | {:error, term()}
  def ask(%Context{} = context, phase, prompt, %OutputContract{} = contract, opts \\ [])
      when phase in [:plan, :execute] do
    bound = Keyword.get(opts, :bound, 2)
    check = Keyword.get(opts, :check, fn _reply -> :ok end)

    reask =
      narrowed(
        Context.reply(context),
        Keyword.get(opts, :reask, &reask_unreadable(context, &1, &2, &3))
      )

    Reask.bounded(
      prompt,
      bound,
      &completion(context, phase, &1, contract, Keyword.get(opts, :launch, [])),
      &again(context, phase, prompt, &1, check, reask)
    )
  end

  defp narrowed(:text, reask), do: reask

  defp narrowed(:schema, reask) do
    fn
      prompt, :no_structured_output, text -> reask.(prompt, :no_structured_output, text)
      _prompt, _reason, _text -> :settled
    end
  end

  defp again(_context, _phase, _prompt, {:ok, reply}, check, _reask) do
    case check.(reply) do
      {:reask, next} when is_binary(next) -> {:reask, next}
      :ok -> :settled
    end
  end

  defp again(%Context{} = context, phase, prompt, {:unreadable, reason, text}, _check, reask) do
    case reask.(prompt, reason, text) do
      {:reask, next} when is_binary(next) ->
        require Logger

        Logger.warning(fn ->
          "agents: the #{context.role_module.role()} #{phase} reply for run " <>
            "#{context.run.id} could not be read " <>
            "(#{inspect(reason, limit: 5, printable_limit: 120)}); asking once more"
        end)

        # `agents/FR-291`: a reply asked about again is a wall. Never raises.
        Lagrange.Engine.Walls.record(%{
          run_id: context.run.id,
          stage_id: stage_id(context),
          code: :reply_reasked,
          detail: %{"call" => to_string(phase)}
        })

        {:reask, next}

      :settled ->
        :settled
    end
  end

  defp again(_context, _phase, _prompt, _refused_or_failed, _check, _reask), do: :settled

  # A context built without a stage (a role's own tests) records the wall on
  # the run.
  defp stage_id(%Context{stage: %{id: id}}), do: id
  defp stage_id(%Context{}), do: nil

  @doc false
  def reask_unreadable(_context, _prompt, {:missing, _key}, _text), do: :settled

  def reask_unreadable(context, prompt, _reason, _text) do
    subject =
      case Context.reply(context) do
        :schema -> "fragment.reask.schema"
        :text -> "fragment.reask"
      end

    note = Lagrange.Engine.Prompt.Fragment.render(subject, "text", %{}, context.profiles)
    {:reask, prompt <> "\n\n" <> String.trim_trailing(note)}
  end

  @doc """
  Asks for a plan, and asks again -- up to `bound` times -- while the reply
  cannot be read: `ask/5` in the plan phase.

  Only a reply that could not be read is asked about again. `{:missing, key}`
  is a plan that was read and refused, and a plan that came back short belongs
  to the role's `self_check/3`: asking until the model says something
  acceptable is how a check becomes a formality.

  `launch` options reach the model call, as `completion/5`'s do.
  """
  @spec planned(Context.t(), String.t(), OutputContract.t(), pos_integer(), keyword()) ::
          {:ok, map()} | {:refused, term()} | {:error, term()}
  def planned(%Context{} = context, prompt, %OutputContract{} = contract, bound, launch \\ []) do
    case ask(context, :plan, prompt, contract, bound: bound, launch: launch) do
      {:unreadable, reason, _text} -> {:error, reason}
      settled -> settled
    end
  end

  @doc """
  The AST `__using__/1` injects.

  Split out so it can be read as data: what must NOT be injected is checked on
  the names defined here. Every role overrides `plan/2` and `execute/3`, so a
  default injected here would be invisible to all of them.
  """
  @spec injection(keyword()) :: Macro.t()
  def injection(opts) do
    role = Keyword.fetch!(opts, :role)
    bound = Keyword.get(opts, :reask_bound, 2)

    quote do
      @behaviour Lagrange.Engine.Roles.Role

      @reask_bound unquote(bound)

      @impl true
      def role, do: unquote(role)

      @doc false
      def objective(%{"objective" => objective}) when is_binary(objective), do: objective
      def objective(_input), do: nil

      @doc false
      def constraints(%{"constraints" => [_ | _] = constraints}),
        do: Enum.map_join(constraints, "\n", &"- #{&1}")

      def constraints(_input), do: "(none)"

      @doc false
      def ask(context, phase, prompt, contract, opts) do
        Lagrange.Engine.Roles.Base.ask(
          context,
          phase,
          prompt,
          contract,
          Keyword.put_new(opts, :bound, @reask_bound)
        )
      end

      @doc false
      def planned(context, prompt, contract) do
        Lagrange.Engine.Roles.Base.planned(context, prompt, contract, @reask_bound)
      end

      @impl true
      def decide(reply, _input), do: {:ok, reply}

      defoverridable role: 0, objective: 1, constraints: 1, ask: 5, planned: 3, decide: 2
    end
  end

  @decision_input %{phase: :execute, pass: nil, input: %{}, plan: %{}, known: %{}}

  @doc "A decision input: `fields` over the defaults (`agents/FR-474`)."
  @spec decision_input(map() | keyword()) :: Role.decision_input()
  def decision_input(fields), do: Map.merge(@decision_input, Map.new(fields))

  @doc """
  The stage's role decision on `reply`, with the stage's pass, input and plan
  and what the stage read beside them (`known`).
  """
  @spec decide(Context.t(), :plan | :execute, map(), map()) :: Role.decision()
  def decide(%Context{role_module: module, stage: stage}, phase, reply, known \\ %{}) do
    module.decide(
      reply,
      decision_input(
        phase: phase,
        pass: stage.pass,
        input: stage.input || %{},
        plan: StageProducts.get(stage, :plan) || %{},
        known: known
      )
    )
  end

  # The roles declared unimplemented, each with its reason, from the pipeline
  # declaration, whose verifiers refuse a role with neither a module nor a reason.
  #
  # ⚠️ Empty is a valid state, not a sign the mechanism is unused.
  @doc "The roles declared unimplemented, mapped to why."
  @spec not_implemented() :: %{optional(atom()) => String.t()}
  def not_implemented, do: Lagrange.Engine.Pipelines.not_implemented()

  @doc """
  The module implementing `role`, or a refusal naming it.
  """
  @spec module_for(atom()) :: {:ok, module()} | {:error, {:role_not_implemented, atom()}}
  def module_for(role) when is_atom(role) do
    case Map.fetch(roles(), role) do
      {:ok, module} -> {:ok, module}
      :error -> {:error, {:role_not_implemented, role}}
    end
  end

  @doc "The roles that have an implementation today."
  @spec implemented() :: [atom()]
  def implemented, do: Map.keys(roles())

  # ⚠️ An unimplemented role is an ABSENT KEY, never a stub module:
  # `Lagrange.Engine.Workers.StageWorker` terminates the run `:not_implemented`
  # naming the stage. The map is the configured pipeline's `roles` section.
  defp roles do
    for {role, module} <- Lagrange.Engine.Pipelines.role_modules(),
        module != nil,
        into: %{},
        do: {role, module}
  end

  @doc """
  beside its outcome.

  ⚠️ Runs `advance/1` in the calling process and takes the account there: the
  account is held process-locally by the model call, so this is called in the
  process that makes the calls, and its answer is what crosses to any other.
  Taken, not read: see `Lagrange.Engine.Roles.Model.HarnessAccount`.
  """
  @spec run(Context.t()) :: %{
          outcome:
            {:ok, Context.t(), map()}
            | {:finished, atom(), map() | nil, Context.t()}
            | {:refused, Role.refusal(), Context.t()}
            | {:error, atom(), map(), Context.t()},
          harness: map() | nil
        }
  def run(%Context{} = context) do
    outcome = advance(context)
    %{outcome: outcome, harness: HarnessAccount.take()}
  end

  @doc """
  Drives one stage from wherever it is to its output.

  Each step persists **before** the next one begins and emits as it goes, so a
  crash between two steps loses at most the step in flight -- and the stage row
  is what the next attempt reads to know where it got to.
  """
  @spec advance(Context.t()) ::
          {:ok, Context.t(), map()}
          | {:finished, atom(), map() | nil, Context.t()}
          | {:refused, Role.refusal(), Context.t()}
          | {:error, atom(), map(), Context.t()}
          | {:escalated, map(), Context.t()}
  def advance(%Context{} = context) do
    context = Context.put_stage(context, StageProducts.loaded(context.stage))

    with {:ok, context} <- ensure_plan(context),
         {:ok, context} <- ensure_size(context),
         {:ok, context} <- ensure_self_check(context),
         {:ok, context} <- escalate?(context) do
      case execute_stage(context) do
        {:ok, output} ->
          context = record_touched(context, output)
          _ = emit_statement(context, Reply.summary(output), :execute)
          {:ok, context, output}

        # ⚠️ Nothing is said here: a closed stage re-entered after the
        # bookkeeping failed already said its statement.
        {:finished, outcome, output} ->
          {:finished, outcome, output, context}

        {:refused, reason} ->
          {:refused, reason, context}

        {:error, cause, detail} ->
          {:error, cause, detail, context}
      end
    else
      # ⚠️ A refusal from the plan step must reach the worker as a refusal, not
      # as `:execution_failed`.
      {:refused, refusal, %Context{} = context} -> {:refused, refusal, context}
      {:error, cause, detail, %Context{} = context} -> {:error, cause, detail, context}
      {:escalated, trigger, %Context{} = context} -> {:escalated, trigger, context}
    end
  end

  @doc """
  Attempts the execute transition against the **persisted** stage.

  Public so the transition can be attempted directly; see the moduledoc.

  ⚠️ Clause order is the guard. `:plan_missing` is checked first because a
  stage with no plan also has no self-check, and reporting the *later* of two
  missing preconditions sends whoever reads it to the wrong place.
  """
  @spec execute_stage(Context.t()) ::
          {:ok, map()}
          | {:finished, atom(), map() | nil}
          | {:refused, Role.refusal()}
          | {:error, atom(), map()}
  # ⚠️ First: the step that costs money is never repeated. A job retried after the
  # bookkeeping failed must not issue the model calls again or overwrite
  # `output`. The stage's own `outcome` is the key.
  def execute_stage(%Context{stage: %Stage{outcome: outcome} = stage})
      when not is_nil(outcome),
      do: {:finished, outcome, StageProducts.get(stage, :output)}

  def execute_stage(%Context{stage: stage} = context) do
    if is_nil(StageProducts.get(stage, :plan)),
      do: {:refused, :plan_missing},
      else: execute_checked(context)
  end

  defp execute_checked(%Context{stage: %Stage{self_check: nil}}),
    do: {:refused, :self_check_missing}

  # ⚠️ Ahead of the preconditions: a failed self-check may finish only as
  # `:self_check_failed`, or the stage could never close.
  #
  # The role read its plan and declined, so no execution is left to guard.
  defp execute_checked(%Context{stage: %Stage{self_check: :failed}}),
    do: {:refused, :self_check_failed}

  defp execute_checked(%Context{stage: %Stage{self_check: :passed} = stage} = context) do
    context.role_module.execute(StageProducts.get(stage, :plan), stage.input, context)
  end

  # --- the two idempotent steps ---------------------------------------------

  # ⚠️ A closed stage re-emits nothing, so this clause comes first.
  #
  # A stage still advancing re-emits its `:plan`, keyed `{run_id, stage_id}`
  # and merged by replacement, so the reader sees the current plan and the
  # stage row is untouched.
  defp ensure_plan(%Context{stage: %Stage{outcome: outcome}} = context)
       when not is_nil(outcome) do
    {:ok, context}
  end

  defp ensure_plan(%Context{stage: stage} = context) do
    case StageProducts.get(stage, :plan) do
      nil -> plan(context)
      plan -> emit_after({:ok, context}, :plan, plan_payload(plan))
    end
  end

  defp plan(%Context{stage: stage} = context) do
    case context.role_module.plan(stage.input, context) do
      {:ok, plan} ->
        planned =
          context
          |> record(&Engine.record_plan(&1, plan, &2))
          |> emit_after(:plan, plan_payload(plan))

        # The statement is said once, by the attempt that authored the plan:
        # prose is append-merged, unlike the `:plan` event.
        with {:ok, %Context{} = context} <- planned do
          _ = emit_statement(context, Reply.summary(plan), :plan)
        end

        planned

      # Not the role's failure and not this module's: see the moduledoc. Passed
      # up untouched so `advance/1`'s `else` can hand it to the worker.
      {:refused, refusal} ->
        {:refused, refusal, context}

      {:error, reason} ->
        {:error, :execution_failed, %{step: :plan, reason: inspect(reason)}, context}
    end
  end

  # The plan itself, and nothing said about it.
  #
  # ⚠️ No summary here: `ensure_plan/1` emits it as the run's own prose, and the
  # run's words stay distinct from the platform's.
  defp plan_payload(plan), do: %{plan: plan}

  # A stage says what it is about to do and what it did, as prose.
  #
  # ⚠️ The statement, not the reply: the decoded map is serialization, not a
  # thing the run said. Absent rather than empty when the role wrote none.
  defp emit_statement(%Context{} = context, statement, phase)
       when is_binary(statement) and statement != "" do
    emit_after({:ok, context}, :model_output, %{
      "text" => statement,
      "phase" => Atom.to_string(phase)
    })
  end

  defp emit_statement(_context, _absent, _phase), do: :ok

  defp ensure_size(%Context{stage: %Stage{outcome: nil} = stage} = context) do
    if measured?(context) and is_nil(StageProducts.get(stage, :size)) do
      size =
        Size.of_plan(StageProducts.get(stage, :plan), stage.input, context.run,
          scope: context.scope
        )

      {:ok, record_size(context, size)}
    else
      {:ok, context}
    end
  end

  defp ensure_size(%Context{} = context), do: {:ok, context}

  defp record_touched(%Context{stage: stage} = context, output) do
    case StageProducts.get(stage, :size) do
      %{} = size ->
        if measured?(context),
          do: record_size(context, Size.touched(size, output)),
          else: context

      _none ->
        context
    end
  end

  defp measured?(%Context{run: run, stage: stage}),
    do: Pipelines.capability(run, stage.role, :measured_by) == :size

  defp record_size(%Context{stage: stage} = context, size) do
    case record(context, &Engine.record_stage_size(&1, size, &2)) do
      {:ok, context} ->
        context

      {:error, _cause, detail, context} ->
        require Logger
        Logger.warning("agents: stage #{stage.id} could not record its size: #{inspect(detail)}")
        context
    end
  end

  defp escalate?(%Context{stage: %Stage{self_check: :passed, outcome: nil} = stage} = context) do
    case Escalation.check(context.run, stage) do
      :proceed ->
        {:ok, context}

      {:escalate, trigger} = escalation ->
        run = Escalation.record(context.run, escalation, scope: context.scope)
        {:escalated, trigger, Context.put_run(context, run)}
    end
  end

  defp escalate?(%Context{} = context), do: {:ok, context}

  defp ensure_self_check(%Context{stage: %Stage{self_check: verdict}} = context)
       when not is_nil(verdict) do
    {:ok, context}
  end

  defp ensure_self_check(%Context{stage: stage} = context) do
    case context.role_module.self_check(StageProducts.get(stage, :plan), stage.input, context) do
      {:ok, verdict, detail} when verdict in [:passed, :failed] ->
        context
        |> record(&Engine.record_self_check(&1, verdict, %{self_check_detail: detail}, &2))
        |> emit_after(:self_check, %{self_check: verdict, detail: detail})

      other ->
        {:error, :unexpected_fault,
         %{step: :self_check, reason: "role returned #{inspect(other)}"}, context}
    end
  end

  # --- persistence and fan-out ----------------------------------------------

  # Every write carries the scope this stage derived from the run record --
  # not an ambient one -- and starts from the stored row: a model call records
  # its harness session on the stage while the context still holds the copy
  # read before it.
  defp record(%Context{} = context, write) do
    opts = [scope: context.scope]

    with {:ok, stored} <- Engine.get_stage(context.stage.id, opts),
         {:ok, %Stage{} = stage} <- write.(StageProducts.carry(stored, context.stage), opts) do
      {:ok, Context.put_stage(context, stage)}
    else
      {:error, reason} ->
        {:error, :unexpected_fault, %{step: :record, reason: inspect(reason)}, context}
    end
  end

  # Streamed **as produced**, which is why this sits between the two steps. The
  # event is emitted only after the write succeeded, so a view never sees a plan
  # the database does not have.
  defp emit_after({:ok, %Context{} = context}, kind, payload) do
    attrs = %{
      run_id: context.run.id,
      kind: kind,
      stage_id: context.stage.id,
      payload: payload
    }

    # ⚠️ A failed emit logs and does not fail the stage: the plan
    # and self-check are on the stage row regardless.
    case Engine.emit_run_event(attrs, scope: context.scope) do
      {:ok, _event} ->
        :ok

      {:error, reason} ->
        require Logger

        Logger.warning(
          "agents: stage #{context.stage.id} recorded #{kind} but could not emit it: " <>
            inspect(reason)
        )
    end

    {:ok, context}
  end

  defp emit_after(other, _kind, _payload), do: other
end
