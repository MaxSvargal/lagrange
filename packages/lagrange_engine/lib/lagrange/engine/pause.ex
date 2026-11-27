defmodule Lagrange.Engine.Pause do
  @moduledoc """
  Parking a run because a person asked, and letting it carry on when they speak
  again.

  A pause IS a gate: a person pressing stop opens a `Gate` of kind
  `:paused` on the executing stage, and opening a gate already parks the run
  (`Lagrange.Engine.Changes.SuspendRun`). There is no `:paused` run state. So a
  paused run gets what every parked run gets:

  | Behaviour | Who provides it |
  |---|---|
  | the run stops counting against its tenant's cap | `:awaiting_input` is not in `Run.executing_states/0` |
  | the run still owns its thread, so no second run begins | the thread's live-run check reads the same live states |
  | a deadline, and an ending for nobody coming back | `Lagrange.Engine.Gates.wait_seconds/0` and the `:expire` trigger |
  | resuming lands on the stage it was parked in | `Gates.decide/4` |

  ⚠️ The deadline is not restated here: `Gates.open/3` owns the one clock.

  The stage parked is the open one (`finished_at` nil), newest first. A running
  run with none parks on its newest stage while that stage's after-checks run
  and before it hands off (`engine/FR-623`); the stop ends the checks, and a
  resume settles the stage again, checks first. Any other run refuses with
  `{:error, {:run_not_pausable, id, reason}}`.

  Once the gate is open, `Lagrange.Engine.Runtime.stop/1` publishes the run's
  stop and the watcher beside the model call interrupts its turn. A resume
  continues that session, told a person stopped it.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Directives
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Runtime
  alias Lagrange.Engine.Workers.StageWorker
  alias Lagrange.AshOpts

  require Logger

  @doc """
  Parks `run` on a `:paused` gate and returns the gate. The run is parked as
  part of opening it; a caller that wants the parked run reads it back. Work
  that does not park is logged, and the pause still holds.

  ## Options

    * `:scope` (required, as everywhere in this domain)
    * `:awaited` -- passed through to the gate; defaults to `%{}`, because what
      this gate waits for is a person who has not spoken yet, and there is no
      decision to describe in advance
  """
  @spec request(Run.t(), keyword()) :: {:ok, Gate.t()} | {:error, term()}
  def request(%Run{} = run, opts \\ []) do
    with {:ok, stage} <- executing_stage(run, opts),
         {:ok, gate} <-
           Gates.open(stage, :paused, Keyword.take(opts, [:scope, :authorize?, :awaited])) do
      # ⚠️ AFTER the gate commits, never before: `Lagrange.Engine.Workers.StageWorker`
      # asks `paused?/2` when a stage's task dies, and a kill with no gate open
      # would be recorded as a crash.
      #
      # Published, not awaited: every invocation of the run,
      # on any node, is interrupted and ended within `stop_grace_ms`.
      :ok = Runtime.stop(run.id)

      # ⚠️ The product's work too (`lifecycle on_pause`): work that outlives
      # the stage would keep arriving.
      #
      # Work that refuses to park comes back as an error; the gate stays open
      # either way, so the run is parked whatever this says.
      case Pipelines.call(
             Pipelines.lifecycle(),
             :on_pause,
             [run.id, AshOpts.take_or_unauthorized(opts)],
             {:ok, []}
           ) do
        {:ok, _parked} ->
          :ok

        {:error, reason} ->
          Logger.warning(
            "agents: run #{run.id} paused, but its work did not park: " <>
              inspect(reason)
          )
      end

      {:ok, gate}
    end
  end

  @doc """
  Carries `sentence` to the parked run and lets it go on. Returns the resumed run.

  `sentence` may be `nil` (the composer's corner resumes without a word): every
  parked item resumes untold, and the allowance is spent all the same.

  Not `Lagrange.Engine.Gates.decide/4`, which resumes at the stage **after** the
  gate; a pause is asked mid-stage and resumes the stage it was parked in.
  Instead:

  1. the sentence is **addressed as a directive** to the parked stage's role,
     so it is delivered exactly once through the usual seam;
  2. the gate is decided, so the expiry sweep does not end the run;
  3. the run takes its tenant slot back and leaves `:awaiting_input` (the slot
     moves first, for the reason `Gates.resumed/2` records);
  4. the stage is **continued**, not re-begun: `continuations` is bumped, so the
     relaunch resumes the session the harness ANNOUNCED
     (`Lagrange.Engine.Harness.put_stage/2`).

  ⚠️ Bounded by the continuation allowance (`allowance/1`). With nothing left,
  it refuses with `{:error, {:pauses_exhausted, run_id}}` and ends the run under
  `:pauses_exhausted` (see `exhausted/5`).

  The job is enqueued on the stage's **own** `attempt`, so `ensure_stage/4`
  finds the open row rather than starting the role's turn over.

  ## Options

    * `:scope` (required, as everywhere in this domain)
    * `:message_id` -- the `Lagrange.Engine.Message` the sentence was sent as,
      named on the directive so its delivery settles the message.
    * `:addressed_item` -- the id of the parked item the sentence is about.
      Only that item hears it; the others resume untold. A run with more than
      one item parked and none named is **refused** here, before the gate is
      decided and before the directive is stamped delivered -- see the
      product's `lifecycle pausable`, and `refusal_message/1` for what the
      surface says about it.
    * `:addressed` -- `[{item_id, sentence, message_id}, ...]`, one send
      reaching several parked items: each hears its own sentence, each
      recorded as its own directive, in one resume. `sentence` is then the
      whole send, for the gate's record, and `:message_id` and
      `:addressed_item` are not read.
    * `:unaddressed` -- `:untold` lets a sentence that names no item resume
      every parked item untold rather than be refused. `send_now/3` sets it:
      a held brief is the run's next instruction, not a sentence about one
      item.
  """
  @spec resume(Run.t(), String.t() | nil, keyword()) ::
          {:ok, Run.t()} | {:error, term()}
  def resume(%Run{} = run, sentence, opts \\ [])
      when is_binary(sentence) or is_nil(sentence) do
    with {:ok, gate} <- paused_gate(run.id, opts),
         # ⚠️ First, before `allowance/1`: a sentence that named no item is
         # refused without spending anything, and the run stays parked so the
         # person can address it and send again.
         :ok <- addressable(run.id, sentence, opts),
         {:ok, stage} <- fetch_stage(gate.stage_id, opts) do
      case allowance(stage) do
        :ok -> relaunch(gate, stage, sentence, opts)
        {:error, reason} -> exhausted(gate, stage, sentence, reason, opts)
      end
    end
  end

  @doc """
  `:paused`'s answer (`engine/FR-454`): `resume` continues the stopped stage
  as `resume/3` does with no sentence; any other action is left to its
  declared effect. A resume past the allowance ends the run and answers with
  it, so the ending commits.
  """
  @spec answer(Gate.t(), map(), Lagrange.Scope.t() | nil) ::
          :decide | {:ok, Run.t()} | {:error, term()}
  def answer(%Gate{} = gate, %{"action" => "resume"}, scope) do
    opts = if scope, do: [scope: scope], else: []

    with {:ok, run} <- fetch_run(gate.run_id, opts) do
      case resume(run, nil, opts) do
        {:error, {:pauses_exhausted, _run_id}} -> fetch_run(gate.run_id, opts)
        outcome -> outcome
      end
    end
  end

  def answer(%Gate{}, _decision, _scope), do: :decide

  @doc """
  Resumes the stage `gate` parked, as a resume without a sentence does, for
  a gate of any kind whose answer is to carry on where it stopped (a lift of
  `:budget_reached`). Spends no pause allowance: the stage is continued
  because its budget was raised, not because a person interrupted it.
  """
  @spec relaunch_gate(Gate.t(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def relaunch_gate(%Gate{} = gate, opts) do
    with {:ok, stage} <- fetch_stage(gate.stage_id, opts) do
      relaunch(gate, stage, nil, opts)
    end
  end

  defp relaunch(gate, stage, sentence, opts) do
    run_id = gate.run_id

    # The stopped invocation is not waited for here. The resumed start job
    # snoozes while the stopped stage's waiter holds the stage lease, so one
    # stage never has two turns, on any node.
    with :ok <- address(run_id, stage.role, sentence, opts),
         {:ok, gate} <- decide(gate, sentence, opts),
         {:ok, _event} <- emit_resumed(gate, stage, sentence, opts),
         # ⚠️ Re-read, never the caller's struct: `AshStateMachine` compares
         # against the struct it is given, and a stale `:running` copy refuses
         # with `NoMatchingTransition` against a resumable run.
         {:ok, parked} <- fetch_run(run_id, opts),
         :ok <- Admission.occupy(parked, AshOpts.take_or_unauthorized(opts)),
         {:ok, run} <-
           Engine.resume_run(
             parked,
             %{current_stage: stage.role},
             AshOpts.take_or_unauthorized(opts)
           ),
         {:ok, stage} <- carry(run, stage, opts),
         # ⚠️ The product's parked items too, mirroring `on_pause` in
         # `request/2`: items a stage started outlive the invocation. Before
         # the job is enqueued, so they produce before the stage maps again.
         :ok <- resume_items(run_id, sentence, opts),
         {:ok, _job} <-
           StageWorker.enqueue(run, stage.role, stage.input,
             attempt: stage.attempt,
             pass: stage.pass,
             # ⚠️ A generation of its own: the start job has usually
             # completed, and a completed job's keys refuse a relaunch.
             generation: "p#{gate.id}"
           ) do
      {:ok, run}
    end
  end

  # ⚠️ Logged, never a stop. By here the run is `:running` and holds its slot,
  # so skipping the enqueue would leave it working forever with no job.
  #
  # The first item that will not start again stops the map, and the rest are
  # left as they are.
  defp resume_items(run_id, sentence, opts) do
    lifecycle = Pipelines.lifecycle()
    ash = AshOpts.take_or_unauthorized(opts)

    with {:ok, items} <- Pipelines.call(lifecycle, :paused_items, [run_id, ash], {:ok, []}),
         instruction = told(items, sentence, opts),
         {:ok, _resumed} <- map_items(items, lifecycle, instruction, heard(ash, opts)) do
      :ok
    else
      {:error, reason} ->
        Logger.warning(
          "agents: run #{run_id} resumed, but its parked items did not: " <> inspect(reason)
        )

        :ok
    end
  end

  defp map_items(items, lifecycle, instruction, heard) do
    Enum.reduce_while(items, {:ok, []}, fn item, {:ok, resumed} ->
      said = instruction.(item)

      case Pipelines.call(lifecycle, :resume_item, [item, said, heard.(item, said)], {:ok, item}) do
        {:ok, item} -> {:cont, {:ok, [item | resumed]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  # The options each item resumes with: the message of the sentence it hears,
  # so the files that sentence carried reach the item's model.
  defp heard(ash, opts) do
    messages =
      Map.new(Keyword.get(opts, :addressed) || [], fn {id, _said, message_id} ->
        {id, message_id}
      end)

    fn
      _item, nil -> ash
      item, _said -> Keyword.put(ash, :message_id, Map.get(messages, item.id, opts[:message_id]))
    end
  end

  # Which sentence each item hears. An item not addressed hears `nil`, never a
  # copy of the sentence: one instruction to every item converges what was
  # meant to diverge. No address reaches every item, which `addressable/3`
  # passed only for one item or under `unaddressed: :untold`.
  defp told(items, sentence, opts) do
    case {Keyword.get(opts, :addressed), Keyword.get(opts, :addressed_item)} do
      {addressed, _item} when is_list(addressed) ->
        instructions = Map.new(addressed, fn {id, said, _message_id} -> {id, said} end)
        &Map.get(instructions, &1.id)

      {nil, nil} ->
        if length(items) > 1 and Keyword.get(opts, :unaddressed) == :untold,
          do: fn _item -> nil end,
          else: fn _item -> sentence end

      {nil, id} ->
        fn item -> if item.id == id, do: sentence end
    end
  end

  @doc """
  Stops a working run and hands it `sentence`, in one press.

  `request/2` followed by `resume/3` -- no new state, no new gate kind. The
  `:paused` gate this leaves decided is the record that a person interrupted
  and what they said (`last_delivery!/2` reads it back). The stop is
  published by `request/2` and not awaited; the stage lease keeps the resumed
  turn from starting beside the stopped one.

  A brief names no item: sent into a run with several items parked and none
  addressed, it is handed to the stage and every item resumes untold, so
  nothing is refused after the run was parked. An item
  named with `:addressed_item` is still the only one that hears it, and a run
  with one item parked hears it.

  Other refusals are `resume/3`'s, unchanged. A refusal from `resume/3` leaves
  the run parked, where the corner's resume still reaches it.

  Options are `resume/3`'s.
  """
  @spec send_now(Run.t(), String.t(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def send_now(%Run{} = run, sentence, opts \\ []) when is_binary(sentence) do
    with {:ok, _gate} <- request(run, Keyword.take(opts, [:scope, :authorize?])) do
      resume(run, sentence, Keyword.put_new(opts, :unaddressed, :untold))
    end
  end

  @doc """
  Stops a working run and continues the same stage at once, so the sentences
  already addressed to it are delivered now rather than at its next boundary. Refusals are `request/2`'s and `resume/3`'s.
  """
  @spec deliver_now(Run.t(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def deliver_now(%Run{} = run, opts \\ []) do
    with {:ok, _gate} <- request(run, Keyword.take(opts, [:scope, :authorize?])) do
      resume(run, nil, Keyword.put_new(opts, :unaddressed, :untold))
    end
  end

  @doc """
  Whether `run_id` is parked on a `:paused` gate.

  Read by `Lagrange.Engine.Workers.StageWorker` when a stage's task dies, which is the
  one place that has to tell a stop this platform caused from a role that broke.

  ⚠️ Answers `false` when it cannot read: reading a fault as a pause would
  swallow a real crash and leave the run with no ending recorded.
  """
  @spec paused?(Ash.UUID.t(), keyword()) :: boolean()
  def paused?(run_id, opts) when is_binary(run_id) do
    case Engine.open_gate_for_run(
           run_id,
           Keyword.put(AshOpts.take_or_unauthorized(opts), :not_found_error?, false)
         ) do
      {:ok, %Gate{kind: :paused}} -> true
      _otherwise -> false
    end
  end

  @doc """
  The last sentence carried to `run`, and which item it was addressed to.

  `%{sentence: String.t(), addressed_item: term()}`, read off
  the most recently decided `:paused` gate, the durable record.

  Raises when the run has never been resumed from a pause, rather than making
  every call site interpret an `{:ok, nil}`.
  """
  @spec last_delivery!(Run.t(), keyword()) :: %{
          sentence: String.t() | nil,
          addressed_item: term()
        }
  def last_delivery!(%Run{} = run, opts \\ []) do
    # The newest decided pause, chosen by the query rather than by reading every
    # gate of the run and picking in Elixir.
    newest_decided_pause = [
      filter: [kind: :paused, decided_at: [is_nil: false]],
      sort: [decided_at: :desc],
      limit: 1
    ]

    case Engine.list_gates_for_run!(
           run.id,
           Keyword.put(AshOpts.take_or_unauthorized(opts), :query, newest_decided_pause)
         ) do
      [] ->
        raise_no_delivery(run)

      [gate] ->
        %{
          sentence: Map.get(gate.decision || %{}, "sentence"),
          addressed_item: Map.get(gate.decision || %{}, "addressed_item")
        }
    end
  end

  defp raise_no_delivery(run) do
    raise ArgumentError, "run #{run.id} has no sentence delivered to a pause"
  end

  @doc """
  What the surface says about a refused resume.

  Worded here, beside the refusals, so a person and a test read the same
  sentence.

  ⚠️ The unaddressed case has to name **choosing a design**, so the person knows
  what to do differently.
  """
  @spec refusal_message(term()) :: String.t()
  def refusal_message({:sentence_unaddressed, _run_id}) do
    "Choose which design this is about. A message sent while several designs " <>
      "are paused is delivered to the one you address it to, so that the others " <>
      "keep going as they were."
  end

  def refusal_message({:unknown_addressed_item, _run_id, _item_id}) do
    "That design is not one of the paused ones. Choose a design that is still " <>
      "waiting and send the message again."
  end

  def refusal_message({:pauses_exhausted, _run_id}) do
    "This run has been resumed as many times as it may be. Start a new run to " <>
      "carry on."
  end

  def refusal_message({:item_not_producing, _item_id}) do
    "That design is not being generated any more, so it could not take the " <>
      "message. Send it again to the design as it is now."
  end

  def refusal_message(_reason), do: "Could not deliver the message."

  # --- internals -------------------------------------------------------------

  # A resume with no sentence addresses no item, so there
  # is nothing to refuse and every parked item carries on untold.
  defp addressable(_run_id, nil, _opts), do: :ok

  defp addressable(run_id, sentence, opts) do
    case Keyword.get(opts, :addressed) do
      nil -> addressable_one(run_id, sentence, opts)
      addressed -> addressable_each(run_id, addressed, opts)
    end
  end

  defp addressable_each(run_id, addressed, opts) do
    Enum.reduce_while(addressed, :ok, fn {item_id, _sentence, _message_id}, :ok ->
      case pausable(run_id, item_id, AshOpts.take_or_unauthorized(opts)) do
        :ok -> {:cont, :ok}
        refused -> {:halt, refused}
      end
    end)
  end

  defp addressable_one(run_id, _sentence, opts) do
    pausable(
      run_id,
      Keyword.get(opts, :addressed_item),
      opts |> AshOpts.take_or_unauthorized() |> Keyword.put(:unaddressed, opts[:unaddressed])
    )
  end

  defp pausable(run_id, target, opts),
    do: Pipelines.call(Pipelines.lifecycle(), :pausable, [run_id, target, opts], :ok)

  # And nothing to deliver. The stage is still continued rather than re-begun,
  # so the relaunch resumes its own session with whatever was already folded in.
  defp address(_run_id, _role, nil, _opts), do: :ok

  defp address(run_id, role, sentence, opts) when is_list(opts) do
    case Keyword.get(opts, :addressed) do
      nil ->
        address_one(run_id, role, sentence, opts)

      addressed ->
        Enum.reduce_while(addressed, :ok, fn {_item_id, said, message_id}, :ok ->
          case address_one(run_id, role, said, Keyword.put(opts, :message_id, message_id)) do
            :ok -> {:cont, :ok}
            refused -> {:halt, refused}
          end
        end)
    end
  end

  # `message_id:` names the sentence's message, so the boundary that takes the
  # directive settles it.
  defp address_one(run_id, role, sentence, opts) do
    address_opts =
      Keyword.put(AshOpts.take_or_unauthorized(opts), :message_id, Keyword.get(opts, :message_id))

    with {:ok, _directive} <- Directives.address(run_id, role, sentence, address_opts) do
      :ok
    end
  end

  # Newest-first, first open one wins: the Coder<->Verifier loop
  # leaves several finished stages and at most one unfinished.
  defp executing_stage(%Run{} = run, opts) do
    case Engine.list_stages_for_run(run.id, AshOpts.take_or_unauthorized(opts)) do
      {:ok, stages} ->
        stages
        |> Enum.reverse()
        |> Enum.find(&is_nil(&1.finished_at))
        |> case do
          nil -> settling_stage(run, stages, opts)
          stage -> {:ok, stage}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp settling_stage(%Run{state: :running} = run, [_ | _] = stages, opts) do
    stage = List.last(stages)

    if stage.outcome == :ok and not handed_off?(stage, opts),
      do: {:ok, stage},
      else: {:error, {:run_not_pausable, run.id, :no_open_stage}}
  end

  defp settling_stage(run, _stages, _opts),
    do: {:error, {:run_not_pausable, run.id, :no_open_stage}}

  defp handed_off?(%Stage{} = stage, opts) do
    case Engine.latest_event_for_stage_of_kind(
           stage.run_id,
           stage.id,
           :handoff,
           Keyword.put(AshOpts.take_or_unauthorized(opts), :not_found_error?, false)
         ) do
      {:ok, nil} -> false
      _handed_off_or_unreadable -> true
    end
  end

  defp paused_gate(run_id, opts) do
    case Engine.open_gate_for_run(
           run_id,
           Keyword.put(AshOpts.take_or_unauthorized(opts), :not_found_error?, false)
         ) do
      {:ok, %Gate{kind: :paused} = gate} -> {:ok, gate}
      {:ok, %Gate{kind: kind}} -> {:error, {:run_not_paused, run_id, kind}}
      {:ok, nil} -> {:error, {:run_not_paused, run_id, :no_open_gate}}
      {:error, reason} -> {:error, reason}
    end
  end

  # ⚠️ The SAME allowance and counter as the role's own continuations:
  # a resume is a continuation, and a separate `pauses`
  # counter would silently double the bound.
  #
  # ⚠️ Unconfigured refuses, like `Lagrange.Engine.StageExecution`'s
  # `continuation_verdict/3`: a default would hide a missing config line.
  defp allowance(%Stage{} = stage) do
    case Pipeline.continuation_bound() do
      {:ok, bound} when stage.continuations < bound -> :ok
      _exhausted_or_unconfigured -> {:error, {:pauses_exhausted, stage.run_id}}
    end
  end

  # The resume with nothing left to spend ENDS the run: a bare `{:error, _}`
  # would leave it parked until the expiry sweep recorded "nobody came back".
  #
  # ⚠️ The sentence is decided onto the gate first, so the record keeps that a
  # person spoke even though the stage never heard them.
  #
  # ⚠️ Failed straight from `:awaiting_input` (see `Lagrange.Engine.Gates`'
  # `apply_rejection/3`): resuming first would let a concurrent admission count
  # a run that is already over.
  defp exhausted(gate, stage, sentence, reason, opts) do
    with {:ok, gate} <- decide(gate, sentence, opts),
         {:ok, run} <- fetch_run(gate.run_id, opts),
         {:ok, _ended} <-
           Engine.fail_run(
             run,
             :pauses_exhausted,
             %{failed_stage: stage.role},
             AshOpts.take_or_unauthorized(opts)
           ) do
      {:error, reason}
    end
  end

  defp fetch_run(run_id, opts) do
    case Ash.get(Run, run_id, AshOpts.take_or_unauthorized(opts)) do
      {:ok, run} -> {:ok, run}
      {:error, _reason} -> {:error, {:run_not_found, run_id}}
    end
  end

  defp fetch_stage(stage_id, opts) do
    case Ash.get(Stage, stage_id, AshOpts.take_or_unauthorized(opts)) do
      {:ok, stage} -> {:ok, stage}
      {:error, _reason} -> {:error, {:stage_not_found, stage_id}}
    end
  end

  # The sentence is recorded on the gate as well as delivered as a directive:
  # the role consumes the directive once, and the gate records what answered it.
  #
  # ⚠️ The addressed item is recorded too, so the transcript
  # says which item a person asked about. `nil` means it addressed none.
  defp decide(gate, sentence, opts) do
    decision = %{
      "sentence" => sentence,
      "addressed_item" => Keyword.get(opts, :addressed_item),
      "addressed_items" => Enum.map(Keyword.get(opts, :addressed) || [], &elem(&1, 0))
    }

    Engine.decide_gate(gate, decision, %{}, AshOpts.take_or_unauthorized(opts))
  end

  # ⚠️ `resumed_at` names the stage's OWN role, not `role_after/1`: that is how
  # a reader tells a pause from the six kinds that move a run forward.
  #
  # ⚠️ The sentence travels ON the event too: the run's events are the feed a
  # person reads back; the transcript does not walk gates.
  defp emit_resumed(gate, stage, sentence, opts) do
    Engine.emit_run_event(
      %{
        run_id: gate.run_id,
        kind: :gate_decided,
        stage_id: gate.stage_id,
        payload: %{
          gate_id: gate.id,
          state: gate.state,
          resumed_at: stage.role,
          paused: true,
          sentence: sentence
        }
      },
      AshOpts.take_or_unauthorized(opts)
    )
  end

  # The delivery boundary, reached as `Lagrange.Engine.StageExecution.continue/1`
  # reaches it: pending directives fold into the relaunched row inside the
  # transaction that counts the continuation.
  defp carry(run, stage, opts) do
    Directives.deliver(run.id, AshOpts.take_or_unauthorized(opts), fn directives ->
      Engine.continue_stage(
        stage,
        %{input: stage.input |> Directives.fold(directives) |> Pipeline.resumed_bound(stage)},
        AshOpts.take_or_unauthorized(opts)
      )
    end)
  end
end
