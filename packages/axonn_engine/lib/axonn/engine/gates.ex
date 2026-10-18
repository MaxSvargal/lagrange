defmodule Axonn.Engine.Gates do
  @moduledoc """
  Opening, deciding, rejecting and expiring decision gates.

  The orchestration that sits between `Axonn.Engine.Gate` (which owns
  the gate's own state) and `Axonn.Engine.Run` (which owns the run's). It
  exists because resuming a run is three writes and a job, and a caller
  performing them in the wrong order produces a run that is running with nobody
  advancing it.

  Resume is at the stage **following** the gate, derived from the stage the
  gate recorded rather than the run's `current_stage`, which several paths
  write. A gate its stage asked (`Pipeline.Stage`'s `asks:`) resumes
  that stage's own pass instead. Prior outputs are intact: they are rows, never process state.

  ## ⚠️ Deciding is one transaction

      gate :decided  ->  run :running  ->  slot occupied  ->  job enqueued

  `decide/3` and `reject/3` run every write inside one
  `Axonn.Engine.Events.transact/2`; the job is an Oban row in the same database.
  A failure at any step rolls the gate back to `:open`, so the person can decide
  again. The job is enqueued last, so it never wakes against a parked run.

  A caller that already holds a transaction (a declared gate `answer`)
  nests: the outermost boundary commits and announces, and an error here rolls
  the caller's unit back with it.
  """

  alias Axonn.Engine
  alias Axonn.Engine.Admission
  alias Axonn.Engine.Cancellation
  alias Axonn.Engine.Run
  alias Axonn.Engine.Gate
  alias Axonn.Engine.Gate.Answer
  alias Axonn.Engine.Gate.Ask
  alias Axonn.Engine.Gate.InvalidAnswer
  alias Axonn.Engine.Events
  alias Axonn.Engine.Pipeline
  alias Axonn.Engine.Pipelines
  alias Axonn.Engine.Stage
  alias Axonn.Engine.TenantAdmission
  alias Axonn.Engine.Transitions
  alias Axonn.Engine.Workers.StageWorker
  alias Axonn.AshOpts

  @default_wait_seconds 24 * 60 * 60

  @doc """
  Opens a gate on a stage, which suspends its run.

  ## Options

    * `:scope` (required)
    * `:awaited` -- what decision is awaited
    * `:expires_at` -- defaults to `wait_seconds/0` from now, or a century
      for a kind declared `expires?: false`
  """
  @spec open(Stage.t(), atom(), keyword()) :: {:ok, Gate.t()} | {:error, term()}
  def open(%Stage{} = stage, kind, opts \\ []) do
    Engine.open_gate(
      %{
        run_id: stage.run_id,
        stage_id: stage.id,
        kind: kind,
        awaited: Keyword.get(opts, :awaited, %{}),
        expires_at: Keyword.get_lazy(opts, :expires_at, fn -> default_expiry(kind) end)
      },
      Keyword.take(opts, [:scope, :authorize?])
    )
  end

  @doc """
  Opens a stage of `role` on `run` and a `kind` gate on it, which parks the
  run. Without a `:scope` the engine opens it on its own authority.
  """
  @spec open_for_run(Run.t(), atom(), atom(), keyword()) :: {:ok, Gate.t()} | {:error, term()}
  def open_for_run(%Run{} = run, role, kind, opts \\ []) do
    opts = Keyword.put_new(opts, :authorize?, Keyword.has_key?(opts, :scope))

    with {:ok, stage} <-
           Engine.begin_stage(
             %{run_id: run.id, role: role, input: %{"objective" => run.instruction}},
             AshOpts.take(opts)
           ) do
      open(stage, kind, opts)
    end
  end

  @doc """
  Supplies a decision and resumes the run at the stage after the gate.

  Refuses a gate that is not `:open` with `{:gate_not_open, id, state}` --
  see `refuse/2` on why the state in that tuple is read after the refusal rather
  than before it.
  """
  @spec decide(String.t(), map(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def decide(gate_id, decision, opts \\ []) when is_binary(gate_id) and is_map(decision) do
    with {:ok, gate} <- fetch(gate_id, opts) do
      case by_action(gate, decision, opts) do
        {:action, action, inputs} -> decide(gate_id, action, inputs, opts)
        :plain -> decide_plain(gate, decision, opts)
      end
    end
  end

  defp decide_plain(gate, decision, opts) do
    with {:ok, run} <- in_one_transaction(gate, opts, fn -> decided(gate, decision, opts) end) do
      record_produced(gate.id, run, :decided, opts)
      {:ok, run}
    end
  end

  # A map carrying `"action"` answers a gate that declares actions by action,
  # so an older caller or a queued job keeps answering it (`agents/FR-454`).
  defp by_action(gate, %{"action" => action} = decision, opts) do
    with {:ok, run} <- fetch_run(gate.run_id, opts),
         %{actions: [_ | _]} <- Pipelines.gate_declaration(run, gate.kind) do
      {:action, action, Map.delete(decision, "action")}
    else
      _no_actions -> :plain
    end
  end

  defp by_action(_gate, _decision, _opts), do: :plain

  @doc """
  Answers a gate by one of its declared actions (`agents/FR-454`). Each input
  and choice the action takes is cast, constrained and checked, a missing one
  takes its default, and the action's effect picks where the run goes. A
  refusal is `{:error, %InvalidAnswer{}}` and leaves the gate open.

  `:record` is a map of facts the caller attests rather than the person
  answers (the variant built, the environment it went to). It is recorded in
  the decision beside the cast answer, never cast, and the answer wins a key
  both carry.
  """
  @spec decide(String.t(), atom() | String.t(), map(), keyword()) ::
          {:ok, Run.t()} | {:error, InvalidAnswer.t() | term()}
  def decide(gate_id, action, inputs, opts) when is_binary(gate_id) and is_map(inputs) do
    with {:ok, gate} <- fetch(gate_id, opts),
         {:ok, run} <- fetch_run(gate.run_id, opts),
         {:ok, declared, decision} <- Answer.cast(gate, run, action, inputs),
         decision = recorded(decision, Keyword.get(opts, :record, %{})),
         {:ok, run} <-
           in_one_transaction(gate, opts, fn -> answered(gate, declared, decision, opts) end) do
      record_produced(gate.id, run, action_name(action), opts)
      {:ok, run}
    end
  end

  defp recorded(decision, record),
    do: record |> Map.new(fn {key, value} -> {to_string(key), value} end) |> Map.merge(decision)

  @doc """
  What the open gate `gate_id` asks, resolved against its run;
  `{:error, {:no_ask, kind}}` for a gate that declares no action and
  `{:error, {:not_open, state}}` for one already settled.
  """
  @spec ask(String.t(), keyword()) :: {:ok, Ask.t()} | {:error, term()}
  def ask(gate_id, opts \\ []) when is_binary(gate_id) do
    with {:ok, gate} <- fetch(gate_id, opts),
         :ok <- still_open(gate),
         {:ok, run} <- fetch_run(gate.run_id, opts) do
      case Ask.of(run, gate.kind, run) do
        nil -> {:error, {:no_ask, gate.kind}}
        ask -> {:ok, %{ask | gate_id: gate.id}}
      end
    end
  end

  defp still_open(%{state: :open}), do: :ok
  defp still_open(%{state: state}), do: {:error, {:not_open, state}}

  # The declared `answer` hook sees the cast decision inside the transaction:
  # `:decide` or `{:decide, decision}` leaves the move to the action, an
  # `InvalidAnswer` rolls back, anything else is the hook's own outcome.
  defp answered(gate, action, decision, opts) do
    case Pipelines.gate_answer(gate.kind) do
      {module, function} ->
        case apply(module, function, [gate, decision, Keyword.get(opts, :scope)]) do
          :decide -> by(gate, action, decision, opts)
          {:decide, decision} -> by(gate, action, decision, opts)
          {:error, %InvalidAnswer{} = invalid} -> {:error, %{invalid | gate_id: gate.id}}
          outcome -> outcome
        end

      nil ->
        by(gate, action, decision, opts)
    end
  end

  defp by(gate, action, decision, opts) do
    with {:ok, gate} <-
           settle(gate, opts, fn ->
             Engine.decide_gate(gate, decision, %{}, AshOpts.take(opts))
           end),
         {:ok, origin_stage} <- fetch_stage(gate.stage_id, opts),
         {:ok, run} <- fetch_run(gate.run_id, opts) do
      effect(action.effect, gate, run, origin_stage, decision, opts)
    end
  end

  defp effect(:resume, gate, run, origin_stage, decision, opts),
    do: moved_on(gate, run, origin_stage, decision, opts)

  defp effect(:cancel, gate, run, _origin_stage, _decision, opts) do
    with {:ok, _event} <- emit_decided(gate, %{cancelled: true}, opts) do
      Cancellation.cancel(run, :cancelled_by_user, opts)
    end
  end

  defp effect({:reruns, :origin}, gate, _run, origin_stage, decision, opts),
    do: rerun(gate, {origin_stage.role, origin_stage.pass}, origin_stage, decision, opts)

  defp effect({kind, name}, gate, run, origin_stage, decision, opts)
       when kind in [:reruns, :skip_to] do
    %Pipeline.Stage{role: role, pass: pass} = Pipeline.stage_at(run, name)

    case kind do
      :reruns -> rerun(gate, {role, pass}, origin_stage, decision, opts)
      :skip_to -> resume(gate, {role, pass}, origin_stage, decision, opts)
    end
  end

  defp rerun(gate, {role, pass}, origin_stage, decision, opts) do
    with {:ok, attempt} <- next_attempt(gate.run_id, role, pass, opts) do
      resume(gate, {role, pass}, origin_stage, decision, Keyword.put(opts, :attempt, attempt))
    end
  end

  defp next_attempt(run_id, role, pass, opts) do
    query = [
      filter: [role: role, pass: pass_filter(pass)],
      sort: [attempt: :desc],
      select: [:attempt],
      limit: 1
    ]

    case Engine.list_stages_for_run(run_id, Keyword.put(AshOpts.take(opts), :query, query)) do
      {:ok, [%{attempt: attempt} | _]} -> {:ok, attempt + 1}
      {:ok, []} -> {:ok, 1}
      {:error, reason} -> {:error, reason}
    end
  end

  defp pass_filter(nil), do: [is_nil: true]
  defp pass_filter(pass), do: [eq: pass]

  defp record_produced(gate_id, run, decision, opts) do
    case fetch(gate_id, opts) do
      {:ok, gate} ->
        answered_event(gate, run, decision)
        Axonn.Engine.Artifacts.record_produced(run, gate, Keyword.get(opts, :scope))

      {:error, _reason} ->
        :ok
    end
  end

  defp answered_event(gate, run, decision) do
    flow = Map.get(run, :pipeline)

    Axonn.Resource.Span.emit(
      [:axonn, :flow, flow, :gate, gate.kind, :answered],
      %{
        ask:
          DateTime.diff(
            gate.decided_at || Axonn.Engine.Clock.now(),
            gate.inserted_at,
            :millisecond
          )
      },
      Axonn.Resource.Span.metadata(%{
        flow: flow,
        gate: gate.kind,
        decision: decision,
        run_id: run.id,
        tenant_id: run.tenant_id
      })
    )
  end

  defp action_name(action) when is_atom(action), do: action

  defp action_name(action) when is_binary(action) do
    String.to_existing_atom(action)
  rescue
    ArgumentError -> :decided
  end

  defp decided(gate, decision, opts) do
    with {:ok, gate} <-
           settle(gate, opts, fn ->
             Engine.decide_gate(gate, decision, %{}, AshOpts.take(opts))
           end),
         {:ok, origin_stage} <- fetch_stage(gate.stage_id, opts),
         {:ok, run} <- fetch_run(gate.run_id, opts) do
      moved_on(gate, run, origin_stage, decision, opts)
    end
  end

  defp moved_on(gate, run, origin_stage, decision, opts) do
    cond do
      Pipeline.asks(run, origin_stage, gate.kind) ->
        asked_again(gate, origin_stage, decision, opts)

      reads_as = Pipelines.stage_reads_as(run, origin_stage.role) ->
        read_as(gate, run, origin_stage, reads_as, decision, opts)

      true ->
        resume(gate, Pipeline.step_after(run, origin_stage), origin_stage, decision, opts)
    end
  end

  # A gate parked at a retired stage resumes AT the stage it reads as
  # (`agents/FR-395`), and the reading is recorded once, on the run.
  defp read_as(gate, run, origin_stage, reads_as, decision, opts) do
    %Pipeline.Stage{role: role, pass: pass} = Pipeline.stage_at(run, reads_as)

    with {:ok, _event} <-
           Engine.emit_run_event(
             %{
               run_id: run.id,
               kind: :declaration_read_as,
               stage_id: origin_stage.id,
               payload: %{
                 "pipeline" => to_string(Pipelines.name(run)),
                 "from" => to_string(origin_stage.role),
                 "to" => to_string(role)
               }
             },
             AshOpts.take(opts)
           ) do
      resume(gate, {role, pass}, origin_stage, decision, opts)
    end
  end

  @doc """
  Resumes the run of an expired gate its stage asked (`Pipeline.Stage`'s
  `asks:`) with the decision the asking module assumes, or answers `:expire`
  when the run expires with its gate.
  """
  @spec carry_on(Gate.t(), keyword()) :: {:ok, Run.t()} | :expire | {:error, term()}
  def carry_on(%Gate{} = gate, opts \\ []) do
    with {:ok, origin_stage} <- fetch_stage(gate.stage_id, opts) do
      case Pipeline.asks(origin_stage, gate.kind) do
        nil ->
          :expire

        asks ->
          in_one_transaction(gate, opts, fn ->
            asked_again(gate, origin_stage, asks.assumed(origin_stage), opts)
          end)
      end
    end
  end

  # The asking pass runs again on its own input and the answers, as its
  # next attempt.
  defp asked_again(gate, origin_stage, decision, opts) do
    %Stage{role: role, pass: pass} = origin_stage

    input =
      (origin_stage.input || %{})
      |> Map.merge(decision)
      |> Map.put("resumed_from_gate", true)

    with {:ok, run} <- fetch_run(gate.run_id, opts),
         {:ok, run} <- resumed(run, %{current_stage: role}, opts),
         {:ok, _event} <- emit_decided(gate, resumed_at(role, pass), opts),
         {:ok, _job} <-
           StageWorker.enqueue(run, role, input, attempt: origin_stage.attempt + 1, pass: pass) do
      {:ok, run}
    end
  end

  @doc """
  Rejects at a gate, recording **which** of two things it did.

    * `:retry` -- back to the producing role, as a new attempt
    * `:terminate` -- the run ends with `:rejected_at_gate`
  """
  @spec reject(String.t(), :retry | :terminate, keyword()) ::
          {:ok, Run.t()} | {:error, term()}
  def reject(gate_id, disposition, opts \\ [])
      when disposition in [:retry, :terminate] and is_binary(gate_id) do
    with {:ok, gate} <- fetch(gate_id, opts),
         {:ok, run} <-
           in_one_transaction(gate, opts, fn -> rejected(gate, disposition, opts) end) do
      ended_already(run)
    end
  end

  # The gate's rejection committed over a run that had already ended: the
  # question is closed, and the caller still hears that the ending was not
  # this call's.
  defp ended_already({:ended_already, run}),
    do: {:error, {:run_not_running, run.id, run.state}}

  defp ended_already(run), do: {:ok, run}

  defp rejected(gate, disposition, opts) do
    with {:ok, gate} <-
           settle(gate, opts, fn ->
             Engine.reject_gate(
               gate,
               disposition,
               %{decision: Keyword.get(opts, :decision, %{})},
               AshOpts.take(opts)
             )
           end) do
      apply_rejection(gate, disposition, opts)
    end
  end

  @doc """
  Expires one open gate and its run, and returns the run.

  Both, and in that order: a gate left `:open` on an `:expired` run is a row the
  sweep finds again on every pass.

  ⚠️ The run half is **not** done here: `Gate.:expire` carries
  `Axonn.Engine.Changes.ExpireRunWithGate` (an `AshOban` trigger names an
  action, not a function). The run is re-read so the caller still gets it.
  """
  @spec expire(Gate.t(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def expire(%Gate{} = gate, opts \\ []) do
    with {:ok, gate} <-
           settle(gate, opts, fn -> Engine.expire_gate(gate, %{}, AshOpts.take(opts)) end) do
      fetch_run(gate.run_id, opts)
    end
  end

  @doc """
  The configured maximum wait before a gate expires.

  Materialised onto each gate at open time rather than read at sweep time -- see
  `Axonn.Engine.Gate` on why a gate expires under the setting it was
  opened under.
  """
  @spec wait_seconds() :: pos_integer()
  def wait_seconds do
    :axonn_engine
    |> Axonn.Config.get_env(__MODULE__, [])
    |> Keyword.get(:wait_seconds, @default_wait_seconds)
  end

  @doc """
  The role that follows `role` in the pipeline's order, or `nil` at the end.

  ⚠️ Delegated to `Axonn.Engine.Pipeline`: a run resumed from a gate
  and a run handed off from a finished stage must land on one role.
  """
  @spec role_after(atom()) :: atom() | nil
  defdelegate role_after(role), to: Axonn.Engine.Pipeline

  # --- internals -------------------------------------------------------------

  # The gate, the slot, the run and the job commit together or not at all.
  #
  # ⚠️ Ash's own action rolls back a refused gate transition before
  # `settle/3` sees it, so the refusal is named here, and only when the gate
  # has left `:open`.
  defp in_one_transaction(gate, opts, fun) do
    case Events.transact([Gate, Run, TenantAdmission], fun) do
      {:ok, {:ok, run}} -> {:ok, run}
      {:error, {:gate_not_open, _id, _state}} = refused -> refused
      {:error, reason} -> label_refusal(gate, reason, opts)
    end
  end

  defp label_refusal(gate, reason, opts) do
    with true <- Transitions.refused?(reason),
         {:error, {:gate_not_open, _id, state}} = refused when state != :open <-
           refuse(gate, opts) do
      refused
    else
      _not_the_gate -> {:error, reason}
    end
  end

  defp default_expiry, do: DateTime.add(Axonn.Engine.Clock.now(), wait_seconds(), :second)

  @unexpiring_seconds 100 * 365 * 24 * 60 * 60

  defp default_expiry(kind) do
    if Pipelines.gate_expires?(kind),
      do: default_expiry(),
      else: DateTime.add(Axonn.Engine.Clock.now(), @unexpiring_seconds, :second)
  end

  defp fetch(gate_id, opts) do
    case Ash.get(Gate, gate_id, AshOpts.take(opts)) do
      {:ok, gate} -> {:ok, gate}
      {:error, _reason} -> {:error, {:gate_not_found, gate_id}}
    end
  end

  defp fetch_run(run_id, opts) do
    case Ash.get(Run, run_id, AshOpts.take(opts)) do
      {:ok, run} -> {:ok, run}
      {:error, _reason} -> {:error, {:run_not_found, run_id}}
    end
  end

  # ⚠️ The **transition** refuses; this only labels the refusal. Reading the
  # state afterwards is not a check, since the decision is already made.
  # Reading *first* and branching on it loses the race.
  defp settle(gate, opts, transition) do
    case transition.() do
      {:ok, gate} -> {:ok, gate}
      {:error, reason} -> classify(gate, reason, opts)
    end
  end

  # ⚠️ Only a **refused transition** becomes `{:gate_not_open, ...}`; every other
  # error is returned as it came.
  #
  # Mapping every error would report a cast failure as a race refusal, a
  # correct-looking message about the wrong thing.
  #
  # ⚠️ A stale record is the same refusal, caught one layer down in
  # `Axonn.Engine.Transitions`.
  defp classify(gate, reason, opts) do
    if Transitions.refused?(reason) do
      refuse(gate, opts)
    else
      {:error, reason}
    end
  end

  defp refuse(gate, opts) do
    state =
      case Ash.get(Gate, gate.id, AshOpts.take(opts)) do
        {:ok, %Gate{state: state}} -> state
        _other -> :unknown
      end

    {:error, {:gate_not_open, gate.id, state}}
  end

  defp fetch_stage(stage_id, opts) do
    case Ash.get(Stage, stage_id, AshOpts.take(opts)) do
      {:ok, stage} -> {:ok, stage}
      {:error, _reason} -> {:error, {:stage_not_found, stage_id}}
    end
  end

  # See the moduledoc for why the job is last.
  defp resume(gate, nil, _origin_stage, _decision, opts) do
    # The gate was opened by the pipeline's final role (a verification override
    # at the Verifier), so deciding completes the run rather than resuming it.
    with {:ok, run} <- fetch_run(gate.run_id, opts),
         {:ok, run} <- resumed(run, %{}, opts),
         {:ok, _event} <- emit_decided(gate, %{resumed_at: nil}, opts) do
      Engine.complete_run(run, %{}, AshOpts.take(opts))
    end
  end

  # A gate resumes at a `{role, pass}`: the briefing's gate at the
  # planner's own `:settle` pass (`agents/FR-268`).
  defp resume(gate, {role, pass}, origin_stage, decision, opts) do
    with {:ok, run} <- fetch_run(gate.run_id, opts),
         {:ok, run} <- resumed(run, %{current_stage: role}, opts),
         {:ok, _event} <- emit_decided(gate, resumed_at(role, pass), opts),
         {:ok, _job} <- enqueue(run, {role, pass}, origin_stage, decision, opts) do
      {:ok, run}
    end
  end

  defp resumed_at(role, nil), do: %{resumed_at: role}
  defp resumed_at(role, pass), do: %{resumed_at: role, pass: pass}

  defp apply_rejection(gate, :retry, opts) do
    with {:ok, run} <- fetch_run(gate.run_id, opts),
         {:ok, stage} <- Ash.get(Stage, gate.stage_id, AshOpts.take(opts)),
         {:ok, run} <- resumed(run, %{current_stage: stage.role}, opts),
         {:ok, _event} <- emit_decided(gate, %{rejected: :retry, role: stage.role}, opts),
         {:ok, _job} <-
           StageWorker.enqueue(run, stage.role, stage.input,
             attempt: stage.attempt + 1,
             pass: stage.pass
           ) do
      {:ok, run}
    end
  end

  # ⚠️ A run that already ended is not failed again: the refusal would roll the
  # gate back and leave the question open over a finished run, for the expiry
  # sweep to trip on. The rejection commits, and `reject/3` reports the run.
  defp apply_rejection(gate, :terminate, opts) do
    with {:ok, run} <- fetch_run(gate.run_id, opts) do
      if run.state in Run.terminal_states(),
        do: {:ok, {:ended_already, run}},
        else: terminate(gate, run, opts)
    end
  end

  defp terminate(gate, run, opts) do
    with {:ok, _event} <- emit_decided(gate, %{rejected: :terminate}, opts),
         # ⚠️ Failed straight from `:awaiting_input`: resuming first would put it
         # back into `executing_states/0` and let a concurrent admission count a
         # run that is about to end.
         {:ok, run} <- Engine.fail_run(run, :rejected_at_gate, %{}, AshOpts.take(opts)) do
      {:ok, run}
    end
  end

  # Parking released the tenant slot, so resuming takes one back. `:resume`
  # sets `holds_tenant_slot?` and the counter moves in the same transaction.
  #
  # ⚠️ The run row is written before the counter row: every transition that
  # releases a slot locks them in that order, so a decision racing a
  # cancellation waits on it instead of deadlocking with it.
  #
  # ⚠️ `Axonn.Engine.Admission.occupy/2` does not consult the cap. See it for
  # why a person's decision is not queued behind another thread's volume.
  defp resumed(run, params, opts) do
    with {:ok, run} <- Engine.resume_run(run, params, AshOpts.take(opts)),
         :ok <- Admission.occupy(run, AshOpts.take(opts)) do
      {:ok, run}
    end
  end

  defp emit_decided(gate, detail, opts) do
    Engine.emit_run_event(
      %{
        run_id: gate.run_id,
        kind: :gate_decided,
        stage_id: gate.stage_id,
        payload: Map.merge(%{gate_id: gate.id, state: gate.state}, detail)
      },
      AshOpts.take(opts)
    )
  end

  # Prior stages' outputs stay intact: `Pipeline.handoff_input/2` is the call
  # an ordinary handoff makes, and the decision rides alongside it, so a
  # replayed job resumes with the same input.
  defp enqueue(run, {role, pass}, origin_stage, decision, opts) do
    input =
      run
      |> Pipeline.handoff_input(origin_stage)
      |> Map.put("gate_decision", decision)
      |> Map.put("resumed_from_gate", true)
      |> with_design_issues(decision)
      |> with_materialized_design(decision)
      |> with_direction(run, decision)

    StageWorker.enqueue(run, role, input, pass: pass, attempt: Keyword.get(opts, :attempt, 1))
  end

  # The chosen lane's direction, and only it (`agents/FR-288`): the plan's
  # `directions` item at the chosen variant's rank (1-based, the lanes'
  # order), lifted to the top of the input so `Pipeline.handoff_input/2`
  # carries it on to the Coder. The other directions never reach a build role.
  #
  # Absent rather than empty when the run has no plan, the plan no such
  # direction, or the lane no rank: the build roles plan as they do today.
  #
  # ⚠️ `authorize?: false`: the revision is the one this run already works
  # against (its `product_plan` artifact), read by its id.
  defp with_direction(input, run, %{"direction_rank" => rank})
       when is_integer(rank) and rank > 0 do
    with plan_id when is_binary(plan_id) <- Engine.run_plan_id(run),
         {:ok, %{content: content}} <- Engine.get_plan(plan_id, authorize?: false),
         %{} = direction <- content |> Map.get("directions", []) |> Enum.at(rank - 1) do
      Map.put(input, "direction", direction)
    else
      _none -> input
    end
  end

  defp with_direction(input, _run, _decision), do: input

  # What the design handoff read past is lifted out of the
  # decision to the top of the input, because `"gate_decision"` rides only on
  # the stage this gate resumes, and the Coder is two hops later.
  # `Pipeline.handoff_input/2` carries the top-level key from here on. Absent
  # rather than empty, like `"conversation"`.
  defp with_design_issues(input, %{"design_issues" => [_ | _] = issues}),
    do: Map.put(input, "design_issues", issues)

  defp with_design_issues(input, _decision), do: input

  # The Planner plans against the materialized design: the decision's variant
  # and environment are lifted here, where they cannot disagree with the
  # admission that let the stage start (the pipeline's shared preflight).
  #
  # Absent rather than empty, like `with_design_issues/2`. Not carried on by
  # `Pipeline.handoff_input/2`: the stage this gate resumes IS the Planner.
  defp with_materialized_design(
         input,
         %{"variant_id" => variant_id, "environment_id" => environment_id}
       )
       when is_binary(variant_id) and is_binary(environment_id) do
    Map.put(input, "materialized_design", %{
      "variant_id" => variant_id,
      "environment_id" => environment_id
    })
  end

  defp with_materialized_design(input, _decision), do: input
end
