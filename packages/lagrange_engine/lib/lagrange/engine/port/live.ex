defmodule Lagrange.Engine.Port.Live do
  @moduledoc """
  The real adapter.

  Every operation is `Lagrange.Engine`' code interfaces plus `Oban` plus
  `Lagrange.Engine.Events`. There is no business logic here: the resources decide.

  ## The subscribe order is the correctness

      1. read the run     -- through its policy; this is the authorization
      2. subscribe        -- live events start queuing in the caller's mailbox
      3. read history     -- everything up to now
      4. join             -- drop live events at or below the last read `seq`

  ⚠️ Subscribe before reading history, never after: the reverse loses events
  emitted in between, an undetectable gap. This order can only duplicate, which
  `seq` detects and `Lagrange.Engine.Port.Subscription` drops.

  `supply_decision/3` takes the run's **latest** gate, not its open one, and
  lets the transition refuse: reading `state == :open` first loses the race to an
  expiry sweep, and an expired gate must be refused distinguishably.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Engine.Port.AgentRuns

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Port.EventView
  alias Lagrange.Engine.Port.RunView
  alias Lagrange.Engine.Port.Subscription
  alias Lagrange.Engine.RunArchive

  @impl true
  def start_run(thread_id, instruction, opts) do
    {scope, request} = Keyword.pop!(opts, :scope)
    {pipeline, request} = Keyword.pop(request, :pipeline)

    with {:ok, run} <-
           Engine.request_run(thread_id, instruction, pipeline,
             scope: scope,
             context: %{request: request}
           ) do
      {:ok, RunView.from_run(run)}
    else
      {:error, error} -> {:error, refusal(error)}
    end
  end

  defp refusal(%{errors: errors} = error) do
    Enum.find_value(errors, error, fn
      %Lagrange.Engine.Run.Request.Refused{reason: reason} -> reason
      _other -> nil
    end)
  end

  defp refusal(error), do: error

  # One load for the recent runs' events, not one query per run. The order is
  # declared, not restated: `Run.:for_thread` sorts `id: :asc`
  # and the `has_many :events` relationship sorts `seq: :asc`.
  @impl true
  def thread_history(thread_id, opts) do
    scope = scope!(opts)

    with {:ok, thread} <- thread(thread_id, opts, scope),
         {:ok, own} <-
           Engine.list_runs_for_thread(thread_id, scope: scope, query: runs_query(opts)),
         runs = lineage(thread, opts, scope) ++ own,
         {older, recent} = Enum.split(runs, -Keyword.get(opts, :recent, length(runs))),
         {:ok, recent} <- Ash.load(recent, [events: events(scope)], scope: scope),
         {:ok, recent} <- archived(recent, opts) do
      {:ok, Enum.map(older, &unread(&1, thread_id)) ++ Enum.map(recent, &history(&1, thread_id))}
    end
  end

  # A fork's source runs through the fork point, and their own source's
  # before them (`studio/FR-392`). A source the scope cannot read adds none.
  defp lineage(thread, opts, scope) do
    with true <- Keyword.get(opts, :lineage, false),
         %{forked_from_thread_id: source_id, forked_from_run_id: run_id}
         when is_binary(source_id) and is_binary(run_id) <- thread,
         {:ok, source} <- Engine.get_thread(source_id, scope: scope),
         {:ok, runs} <-
           Engine.list_runs_for_thread(source_id, scope: scope, query: runs_query([])) do
      lineage(source, opts, scope) ++ (runs |> through(run_id) |> only(opts))
    else
      _none -> []
    end
  end

  defp through(runs, run_id) do
    case Enum.find_index(runs, &(&1.id == run_id)) do
      nil -> []
      index -> Enum.take(runs, index + 1)
    end
  end

  defp only(runs, opts) do
    case Keyword.fetch(opts, :only) do
      {:ok, run_ids} -> Enum.filter(runs, &(&1.id in run_ids))
      :error -> runs
    end
  end

  @fields [:tenant_id, :events_archived_at, :message_id | RunView.fields()]

  defp runs_query(opts) do
    case Keyword.fetch(opts, :only) do
      {:ok, run_ids} -> [filter: [id: [in: run_ids]], select: @fields]
      :error -> [select: @fields]
    end
  end

  # A compacted run's whole stream, from its archive (`agents/FR-431`): one
  # object per run, so asked for only with `:only`.
  defp archived(runs, opts) do
    if Keyword.get(opts, :archived, false) do
      Enum.reduce_while(runs, {:ok, []}, fn run, {:ok, acc} ->
        case archive(run) do
          {:ok, run} -> {:cont, {:ok, [run | acc]}}
          error -> {:halt, error}
        end
      end)
      |> then(fn
        {:ok, runs} -> {:ok, Enum.reverse(runs)}
        error -> error
      end)
    else
      {:ok, runs}
    end
  end

  defp archive(%Run{events_archived_at: %DateTime{}} = run) do
    with {:ok, events} <- RunArchive.read(run), do: {:ok, %{run | events: events}}
  end

  defp archive(run), do: {:ok, run}

  defp thread(thread_id, opts, scope) do
    case Keyword.get(opts, :thread) do
      %{id: ^thread_id} = thread -> {:ok, thread}
      _absent_or_another -> Engine.get_thread(thread_id, scope: scope)
    end
  end

  # ⚠️ An explicit query, not the bare `:events` atom: a relationship loaded by name
  # does not carry this scope's context into `RunEvent`'s tenant policy, so every run
  # comes back with an empty transcript, silently.
  defp events(scope) do
    Lagrange.Engine.RunEvent
    |> Ash.Query.for_read(:read, %{}, scope: scope)
    |> Ash.Query.sort(seq: :asc)
  end

  defp history(run, thread_id) do
    %{
      run: RunView.from_run(run),
      events: Enum.map(run.events, &EventView.from_event/1),
      unread?: false,
      source?: run.thread_id != thread_id,
      message_id: run.message_id
    }
  end

  defp unread(run, thread_id),
    do: %{
      run: RunView.from_run(run),
      events: [],
      unread?: true,
      source?: run.thread_id != thread_id,
      message_id: run.message_id
    }

  # ⚠️ The thread is read first, as in `thread_history/2`: otherwise another
  # tenant's thread answers "no runs" instead of refusing. `not_found_error?: false`
  # applies to the **run**, which may genuinely not exist.
  @impl true
  def latest_run(thread_id, opts) do
    scope = scope!(opts)

    with {:ok, _thread} <- Engine.get_thread(thread_id, scope: scope),
         {:ok, run} <-
           Engine.latest_run_for_thread(thread_id,
             scope: scope,
             not_found_error?: false,
             query: [select: RunView.fields()]
           ) do
      {:ok, run_view(run)}
    end
  end

  # No thread read first, unlike `latest_run/2`: the runs' own read policy is
  # the filter, and a thread the scope cannot see simply has no key. See the
  # callback on why that is fine for a display read and only for one.
  @impl true
  def latest_runs([], _opts), do: {:ok, %{}}

  def latest_runs(thread_ids, opts) do
    scope = scope!(opts)

    with {:ok, runs} <-
           Engine.latest_runs_for_threads(thread_ids,
             scope: scope,
             query: [select: RunView.fields()]
           ) do
      {:ok, Map.new(runs, &{&1.thread_id, RunView.from_run(&1)})}
    end
  end

  defp run_view(nil), do: nil
  defp run_view(run), do: RunView.from_run(run)

  @impl true
  def subscribe(run_id, opts) do
    scope = scope!(opts)
    after_seq = Keyword.get(opts, :after_seq, 0)

    # ⚠️ The read is the authorization. `Lagrange.Engine.Events.subscribe/1` takes
    # the run struct rather than its id for exactly this reason -- see its
    # docstring on why a uuid is not a credential.
    with {:ok, run} <- Engine.get_run(run_id, scope: scope),
         {:ok, ref} <- Events.subscribe(run),
         {:ok, events} <- Engine.list_events_for_run_after(run.id, after_seq, scope: scope) do
      subscription = Subscription.new(__MODULE__, run.id, ref, after_seq)

      {subscription, delivered} =
        Subscription.absorb_history(subscription, Enum.map(events, &EventView.from_event/1))

      {:ok, subscription, delivered}
    end
  end

  @impl true
  def unsubscribe(%Subscription{ref: ref}) when is_binary(ref) do
    _ = Events.unsubscribe(ref)
    :ok
  end

  def unsubscribe(%Subscription{}), do: :ok

  @impl true
  def decode_message(%Subscription{}, {:run_event, data}) when is_map(data) do
    EventView.from_data(data)
    |> case do
      {:ok, event} -> {:ok, event}
      :error -> :ignore
    end
  end

  def decode_message(%Subscription{}, _message), do: :ignore

  @impl true
  def supply_decision(run_id, decision, opts) do
    scope = scope!(opts)

    with {:ok, run} <- Engine.get_run(run_id, scope: scope),
         {:ok, gate} <- latest_gate(run, scope),
         {:ok, gate} <- Engine.answer_gate(gate, decision, scope: scope) do
      {:ok, RunView.from_run(gate.__metadata__.run)}
    else
      {:error, error} -> {:error, refusal(error)}
    end
  end

  @impl true
  def cancel_run(run_id, opts) do
    scope = scope!(opts)

    with {:ok, run} <- Engine.get_run(run_id, scope: scope),
         {:ok, run} <- Engine.cancel_run(run, :cancelled_by_user, %{}, scope: scope) do
      {:ok, RunView.from_run(run)}
    end
  end

  @impl true
  def delete_thread(thread_id, opts) do
    scope = scope!(opts)

    # ⚠️ Runs first, thread second: a run whose thread is gone is one nothing will
    # ever cancel, and it keeps spending.
    with {:ok, thread} <- Engine.get_thread(thread_id, scope: scope),
         {:ok, runs} <- Engine.list_runs_for_thread(thread_id, scope: scope),
         {:ok, cancelled} <- cancel_in_progress(runs, scope),
         {:ok, _thread} <- Engine.delete_thread(thread, %{}, scope: scope) do
      {:ok, %{thread_id: thread.id, cancelled: cancelled}}
    end
  end

  # --- internals -------------------------------------------------------------

  defp scope!(opts), do: Keyword.fetch!(opts, :scope)

  # Latest, not open -- see the moduledoc.
  defp latest_gate(run, scope) do
    case Engine.list_gates_for_run(run.id, scope: scope) do
      {:ok, []} -> {:error, {:no_gate_open, run.id}}
      {:ok, gates} -> {:ok, List.last(gates)}
      {:error, reason} -> {:error, reason}
    end
  end

  defp cancel_in_progress(runs, scope) do
    runs
    |> Enum.filter(&(&1.state not in RunView.terminal_states()))
    |> Enum.reduce_while({:ok, []}, fn run, {:ok, acc} ->
      case Engine.cancel_run(run, :cancelled_thread_deleted, %{}, scope: scope) do
        {:ok, run} -> {:cont, {:ok, acc ++ [RunView.from_run(run)]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end
end
