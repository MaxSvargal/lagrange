if Mix.env() == :test do
  defmodule Lagrange.Engine.Port.Fake do
    @moduledoc """
    The in-memory adapter, compiled only in `:test`.

    `enabled?/0` reads a **compile-time** flag that only `config/test.exs` sets.

    It can produce hostile runs because the contract requires it: a fake that only
    emits well-formed, in-order, promptly terminating runs tests an easier
    operation than the real one. **Recording an event and delivering it are
    separate operations here**, as with `RunEvent`'s `fan_out?`, and every hostile
    case is built from those primitives:

    | Contract obligation | Built from |
    |---|---|
    | events arriving out of order | `emit(…, deliver: false)`, then `emit/3`, then `replay/2` on the earlier one |
    | duplicates at the replay/live join | `replay/2` on an event already delivered |
    | a subscriber joining late, at any point | `subscribe/2` at any time; every event is durable here |
    | a run that stalls with no terminal event | the default -- nothing terminates a fake run but `terminate/3` |
    | a terminal failure **inside** a self-heal loop | `emit(:verification_attempt)`, then `terminate/3` with no `stage_finished` |
    | a gate expiring while a decision is in flight | `open_gate/3`, `expire_gate/1`, then `supply_decision/3` |
    | a cancellation arriving after termination | `terminate/3`, then `cancel_run/2` |
    | a disconnect and reconnect during replay | `unsubscribe/1` part-way, then `subscribe/2` with `after_seq:` |

    None of those is a mode the fake is put into; they are ordinary calls in an
    order a real system can produce.

    It does not fake authorization: every operation ignores its scope, so the
    tenant-isolation check runs against the live adapter alone.
    """
    @moduledoc tier: :public
    @behaviour Lagrange.Engine.Port.AgentRuns

    alias Lagrange.Engine.Clock
    alias Lagrange.Engine.Pipeline
    alias Lagrange.Engine.Port.EventView
    alias Lagrange.Engine.Port.RunView
    alias Lagrange.Engine.Port.Subscription

    @enabled Application.compile_env(:lagrange_engine, [__MODULE__, :enabled], false)

    @doc """
    Whether this adapter may run at all.

    Compile-time, so it is a property of the build rather than of the process
    it runs in.
    """
    @spec enabled?() :: boolean()
    def enabled?, do: @enabled

    @doc """
    Starts the store.

    Refuses with `{:error, :fake_adapter_refused}` in any build where
    `enabled?/0` is false.

    ⚠️ The two bodies are chosen at **compile time**: in a production build the
    clause that starts the store is not compiled at all. Every other function
    addresses the store by name, so needs no such treatment.
    """
    @spec start_link(keyword()) :: {:ok, pid()} | {:error, term()}
    if @enabled do
      def start_link(opts \\ []) do
        Agent.start_link(&empty/0, Keyword.put_new(opts, :name, __MODULE__))
      end
    else
      def start_link(_opts \\ []), do: {:error, :fake_adapter_refused}
    end

    @doc false
    def child_spec(opts), do: %{id: __MODULE__, start: {__MODULE__, :start_link, [opts]}}

    @doc "Discards every thread, run and subscriber. Test setup only."
    @spec reset() :: :ok
    def reset, do: Agent.update(__MODULE__, fn _state -> empty() end)

    defp empty, do: %{threads: %{}, runs: %{}}

    # --- the port ---------------------------------------------------------------

    @impl true
    def start_run(thread_id, instruction, opts) do
      # ⚠️ The pipeline's head, not a literal, so the fake and `Lagrange.Engine.Port.Live`
      # agree on where a run begins; no conformance check reads the starting stage.
      route = Keyword.get(opts, :route, :brief)
      starting_stage = Keyword.get_lazy(opts, :starting_stage, fn -> route_start(route) end)

      Agent.get_and_update(__MODULE__, fn state ->
        thread = Map.get(state.threads, thread_id, %{id: thread_id, state: :active})

        cond do
          thread.state != :active ->
            {{:error, {:thread_not_open, thread_id, thread.state}}, state}

          occupant(state, thread_id) ->
            {{:error, {:thread_slot_taken, thread_id, occupant(state, thread_id)}}, state}

          true ->
            run = new_run(thread_id, instruction, starting_stage, route)

            state =
              state
              |> put_in([:threads, thread_id], thread)
              |> put_in([:runs, run.view.id], run)

            {{:ok, run.view}, state}
        end
      end)
    end

    # ⚠️ The fake refuses a second active run on a thread, as the live adapter's
    # partial unique index does, so Studio cannot offer a flow that fails only live.
    #
    # An `:admitted` run is not an occupant: it holds no slot, which is what lets a
    # run queue behind a running one.
    defp occupant(state, thread_id) do
      state.runs
      |> Map.values()
      |> Enum.find_value(fn run ->
        if run.view.thread_id == thread_id and run.view.state in [:running, :awaiting_input],
          do: run.view.id
      end)
    end

    @impl true
    def thread_history(thread_id, opts) do
      Agent.get(__MODULE__, fn state ->
        runs =
          state.runs
          |> Map.values()
          |> Enum.filter(&(&1.view.thread_id == thread_id))
          |> Enum.filter(&(opts[:only] == nil or &1.view.id in opts[:only]))
          |> Enum.sort_by(& &1.opened_at)

        {older, recent} = Enum.split(runs, -Keyword.get(opts, :recent, length(runs)))

        {:ok,
         Enum.map(older, &%{run: &1.view, events: [], unread?: true}) ++
           Enum.map(recent, &%{run: &1.view, events: &1.events, unread?: false})}
      end)
    end

    # ⚠️ The **last** by `opened_at`, the order `thread_history/2` returns, never a
    # second ordering rule.
    @impl true
    def latest_run(thread_id, _opts) do
      Agent.get(__MODULE__, fn state ->
        latest =
          state.runs
          |> Map.values()
          |> Enum.filter(&(&1.view.thread_id == thread_id))
          |> Enum.sort_by(& &1.opened_at)
          |> List.last()

        {:ok, latest && latest.view}
      end)
    end

    # The same "last by `opened_at`" as `latest_run/2`, grouped, so the two
    # cannot disagree about a thread's newest run.
    @impl true
    def latest_runs(thread_ids, _opts) do
      wanted = MapSet.new(thread_ids)

      Agent.get(__MODULE__, fn state ->
        latest =
          state.runs
          |> Map.values()
          |> Enum.filter(&MapSet.member?(wanted, &1.view.thread_id))
          |> Enum.sort_by(& &1.opened_at)
          |> Map.new(&{&1.view.thread_id, &1.view})

        {:ok, latest}
      end)
    end

    @impl true
    def subscribe(run_id, opts) do
      after_seq = Keyword.get(opts, :after_seq, 0)
      ref = make_ref()
      subscriber = self()

      Agent.get_and_update(__MODULE__, fn state ->
        case Map.fetch(state.runs, run_id) do
          {:ok, run} ->
            state =
              put_in(state, [:runs, run_id, :subscribers], [{subscriber, ref} | run.subscribers])

            subscription = Subscription.new(__MODULE__, run_id, ref, after_seq)

            {subscription, delivered} =
              Subscription.absorb_history(
                subscription,
                Enum.filter(run.events, &(&1.seq > after_seq))
              )

            {{:ok, subscription, delivered}, state}

          :error ->
            {{:error, {:run_not_found, run_id}}, state}
        end
      end)
    end

    @impl true
    def unsubscribe(%Subscription{run_id: run_id, ref: ref}) do
      Agent.update(__MODULE__, fn state ->
        case Map.fetch(state.runs, run_id) do
          {:ok, run} ->
            put_in(
              state,
              [:runs, run_id, :subscribers],
              Enum.reject(run.subscribers, &(elem(&1, 1) == ref))
            )

          :error ->
            state
        end
      end)
    end

    @impl true
    def decode_message(%Subscription{ref: ref}, {:agent_run_event, ref, %EventView{} = event}),
      do: {:ok, event}

    def decode_message(%Subscription{}, _message), do: :ignore

    @impl true
    def supply_decision(run_id, decision, _opts) do
      Agent.get_and_update(__MODULE__, fn state ->
        with {:ok, run} <- Map.fetch(state.runs, run_id),
             %{state: :open} = gate <- run.gate do
          run = %{run | gate: %{gate | state: :decided, decision: decision}}
          view = %{run.view | state: :running, current_stage: resumed_stage(run.view)}
          {{:ok, view}, put_in(state, [:runs, run_id], %{run | view: view})}
        else
          :error -> {{:error, {:run_not_found, run_id}}, state}
          nil -> {{:error, {:no_gate_open, run_id}}, state}
          %{state: found} -> {{:error, {:gate_not_open, run_id, found}}, state}
        end
      end)
    end

    @impl true
    def cancel_run(run_id, _opts) do
      Agent.get_and_update(__MODULE__, fn state ->
        case Map.fetch(state.runs, run_id) do
          {:ok, run} ->
            if RunView.terminal?(run.view) do
              {{:error, {:run_not_cancellable, run_id, run.view.state}}, state}
            else
              terminate_run(state, run, :cancelled, :cancelled_by_user)
            end

          :error ->
            {{:error, {:run_not_found, run_id}}, state}
        end
      end)
    end

    @impl true
    def delete_thread(thread_id, _opts) do
      Agent.get_and_update(__MODULE__, fn state ->
        in_progress =
          state.runs
          |> Map.values()
          |> Enum.filter(&(&1.view.thread_id == thread_id and not RunView.terminal?(&1.view)))

        {state, cancelled} =
          Enum.reduce(in_progress, {state, []}, fn run, {state, acc} ->
            {{:ok, view}, state} =
              terminate_run(state, run, :cancelled, :cancelled_thread_deleted)

            {state, acc ++ [view]}
          end)

        state = put_in(state, [:threads, thread_id], %{id: thread_id, state: :deleted})
        {{:ok, %{thread_id: thread_id, cancelled: cancelled}}, state}
      end)
    end

    # --- fault injection --------------------------------------------------------

    @doc """
    Records one event and, unless told otherwise, delivers it.

    ## Options

      * `:deliver` -- default `true`. `false` records the event durably without
        fanning it out, which is what every out-of-order and late-arrival case is
        built from.
      * `:stage_id`
    """
    @spec emit(String.t(), atom(), map(), keyword()) :: {:ok, EventView.t()} | {:error, term()}
    def emit(run_id, kind, payload \\ %{}, opts \\ []) do
      Agent.get_and_update(__MODULE__, fn state ->
        case Map.fetch(state.runs, run_id) do
          {:ok, run} ->
            event = %EventView{
              id: Ash.UUID.generate(),
              run_id: run_id,
              seq: run.next_seq,
              kind: kind,
              stage_id: Keyword.get(opts, :stage_id),
              payload: payload,
              occurred_at: Clock.now()
            }

            run = %{run | events: run.events ++ [event], next_seq: run.next_seq + 1}
            if Keyword.get(opts, :deliver, true), do: fan_out(run, event)
            {{:ok, event}, put_in(state, [:runs, run_id], run)}

          :error ->
            {{:error, {:run_not_found, run_id}}, state}
        end
      end)
    end

    @doc """
    Delivers an already-recorded event again, or for the first time.

    The single primitive behind both *out of order* (deliver a later event, then
    an earlier one) and *duplicated at the join* (deliver one already delivered).
    """
    @spec replay(String.t(), pos_integer()) :: :ok | {:error, term()}
    def replay(run_id, seq) do
      Agent.get(__MODULE__, fn state ->
        with {:ok, run} <- Map.fetch(state.runs, run_id),
             %EventView{} = event <- Enum.find(run.events, &(&1.seq == seq)) do
          fan_out(run, event)
          :ok
        else
          :error -> {:error, {:run_not_found, run_id}}
          nil -> {:error, {:event_not_recorded, run_id, seq}}
        end
      end)
    end

    @doc "Opens a decision gate on a run and emits `gate_opened`."
    @spec open_gate(String.t(), map()) :: {:ok, EventView.t()} | {:error, term()}
    def open_gate(run_id, awaited \\ %{}) do
      Agent.update(__MODULE__, fn state ->
        case Map.fetch(state.runs, run_id) do
          {:ok, run} ->
            view = %{run.view | state: :awaiting_input}

            put_in(state, [:runs, run_id], %{
              run
              | gate: %{state: :open, awaited: awaited, decision: nil},
                view: view
            })

          :error ->
            state
        end
      end)

      emit(run_id, :gate_opened, %{awaited: awaited})
    end

    @doc "Expires an open gate. The run stays suspended; the gate stops accepting."
    @spec expire_gate(String.t()) :: :ok
    def expire_gate(run_id) do
      Agent.update(__MODULE__, fn state ->
        case Map.fetch(state.runs, run_id) do
          {:ok, %{gate: %{} = gate} = run} ->
            put_in(state, [:runs, run_id], %{run | gate: %{gate | state: :expired}})

          _other ->
            state
        end
      end)
    end

    @doc """
    Ends a run and emits its `terminal` event.

    ⚠️ It emits **no** `stage_finished` first: the contract requires a run that
    fails terminally *inside* a self-heal loop rather than at a stage boundary.
    """
    @spec terminate(String.t(), atom(), atom()) :: {:ok, RunView.t()} | {:error, term()}
    def terminate(run_id, state_name \\ :failed, cause \\ :execution_failed) do
      Agent.get_and_update(__MODULE__, fn state ->
        case Map.fetch(state.runs, run_id) do
          {:ok, run} -> terminate_run(state, run, state_name, cause)
          :error -> {{:error, {:run_not_found, run_id}}, state}
        end
      end)
    end

    # --- internals --------------------------------------------------------------

    # Where a decided gate resumes the run: `Pipeline.role_after/1` of the stage
    # that parked, as `Lagrange.Engine.Gates.decide/4` does. A run gated before any
    # stage ran resumes at the head.
    @doc """
    Where a run begins when the caller does not say.

    The configured pipeline's head, as `Lagrange.Engine.Port.Live` reads it, so the
    two cannot disagree about where a run begins.
    """
    @spec default_starting_stage() :: atom()
    def default_starting_stage, do: Pipeline.head().role

    defp resumed_stage(%{current_stage: nil}), do: Pipeline.head().role
    defp resumed_stage(%{current_stage: stage}), do: Pipeline.role_after(stage) || stage

    defp route_start(route) do
      case Lagrange.Engine.Routes.start(route) do
        {role, _pass} -> role
        nil -> default_starting_stage()
      end
    end

    defp new_run(thread_id, instruction, starting_stage, route) do
      now = Clock.now()

      %{
        view: %RunView{
          id: Ash.UUID.generate(),
          thread_id: thread_id,
          instruction: instruction,
          state: :admitted,
          starting_stage: starting_stage,
          route: route,
          current_stage: nil,
          admitted_at: now
        },
        events: [],
        next_seq: 1,
        subscribers: [],
        gate: nil,
        opened_at: System.unique_integer([:monotonic])
      }
    end

    # ⚠️ Terminal state and event in one step: exactly one terminal event per run is a
    # contract term (`Lagrange.Engine.Changes.EmitTerminalEvent`), and a fake that skipped
    # it would pass a suite the live adapter fails.
    defp terminate_run(state, run, state_name, cause) do
      if RunView.terminal?(run.view) do
        {{:error, {:run_not_cancellable, run.view.id, run.view.state}}, state}
      else
        view = %{
          run.view
          | state: state_name,
            current_stage: nil,
            terminal_cause: cause,
            terminated_at: Clock.now()
        }

        event = %EventView{
          id: Ash.UUID.generate(),
          run_id: view.id,
          seq: run.next_seq,
          kind: :terminal,
          payload: %{
            state: state_name,
            terminal_cause: cause,
            failed_stage: run.view.current_stage
          },
          occurred_at: Clock.now()
        }

        run = %{run | view: view, events: run.events ++ [event], next_seq: run.next_seq + 1}
        fan_out(run, event)
        {{:ok, view}, put_in(state, [:runs, view.id], run)}
      end
    end

    defp fan_out(run, event) do
      Enum.each(run.subscribers, fn {pid, ref} ->
        send(pid, {:agent_run_event, ref, event})
      end)
    end
  end
end
