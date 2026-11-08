defmodule Lagrange.Engine.Port.AgentRuns do
  @moduledoc """
  The Agent Runs port: the seam Studio's conversation surface is built against.
  Studio depends on this contract, not on an implementation.

  The contract lists six operations; one a Studio view merely finds convenient
  belongs in the view:

  | Contract operation | Callback(s) |
  |---|---|
  | start a run on a thread, with an instruction | `c:start_run/3` |
  | read a thread's history to date | `c:thread_history/2`, `c:latest_run/2`, `c:latest_runs/2` |
  | subscribe to a run's events, optionally from a point | `c:subscribe/2`, `c:unsubscribe/1`, `c:decode_message/2` |
  | supply a decision to a suspended run | `c:supply_decision/3` |
  | cancel a run | `c:cancel_run/2` |
  | delete a thread | `c:delete_thread/2` |

  The three under *subscribe* are one operation's lifecycle: open, close, and decode
  this adapter's transport message into an event, so consumers never see a raw
  transport message. `c:latest_run/2` and `c:latest_runs/2` ask the
  history question at narrower widths, for status consumers that need only the last run.

  ⚠️ The callback list is fixed by the contract; growing it needs the contract
  to change first.

  `absorb/2` is a concrete function, not a callback: it decodes through the adapter
  and delegates ordering, deduplication and cross-run filtering to
  `Lagrange.Engine.Port.Subscription`.

  ## What this port must not do

  **It must not authorize.** Reads are authorized by `Ash.Policy.Authorizer` on the
  underlying resources; isolation in a seam holds only for callers who go through
  the seam.

  ⚠️ Delegating is not skipping: a `Phoenix.PubSub` topic authorizes nothing, so
  `Port.Live`'s `c:subscribe/2` reads the run through its policy first and subscribes
  only to what it was allowed to read.

  ## Binding

  Configuration, and `Port.Live` is the default. The in-memory fake lives in
  `test/support`, so no other build can bind it.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.Port.AgentRuns.Refused
  alias Lagrange.Engine.Port.EventView
  alias Lagrange.Engine.Port.RunView
  alias Lagrange.Engine.Port.Subscription
  alias Lagrange.Engine.Workers.StageWorker

  @typedoc """
  Options every operation takes.

  `:scope` is required and is `Lagrange.Scope.t()`. It is what the underlying
  resources authorize against; there is no operation here that does anything
  without one.
  """
  @type opts :: keyword()

  @typedoc """
  One run and everything it has emitted, as `c:thread_history/2` returns it.
  `unread?` is a run older than `:recent`, returned with no events.
  `source?` is a run of the fork's source, read with `:lineage`.
  `message_id` is the message the run was started from, if any.
  """
  @type run_history :: %{
          required(:run) => RunView.t(),
          required(:events) => [EventView.t()],
          required(:unread?) => boolean(),
          optional(:source?) => boolean(),
          optional(:message_id) => String.t() | nil
        }

  @doc """
  Starts a run on a thread from a person's instruction.

  Returns as soon as the run is durable and its first stage is queued -- the
  reference outlives the caller's connection, which is the operation's stated
  obligation and the reason nothing here waits for the run to progress.

  ## Options

    * `:scope` (required)
    * `:route` -- the route the run takes (`Lagrange.Engine.Routes`), `:brief`
      by default. The run starts at the route's first step, past each
      optional stage its switches turn off; each skip is recorded.
    * `:route_decided_by`, `:route_reason`, `:route_facts` -- who chose the
      route, the reason code and its facts; `:rule` and `:backfill` by
      default.
    * `:origin` -- `:live` by default, `:replay` for a replay's run.
    * `:executor_mode` -- `:live` by default; `:record` keeps each executor
      call's reply, `:replay` serves it (`agents/FR-420`, `agents/FR-421`).
    * `:pipeline` -- the pipeline the run reads its stages from; by default
      the one that declares `:route` (`agents/FR-393`).
    * `:experiment_arm_id` -- the arm a replay forces; without it the
      project is assigned by `Lagrange.Engine.Evals.Experiments.arm_for/2`.
    * `:starting_stage` -- a step later than the route's first, for a caller
      that resumes one.
    * `:environment_id` -- the project environment this run acts in.
      Optional. A run without one attaches to no sandbox; a run with one
      attaches to that environment's, provisioning it only if the environment
      has none, and is refused or made to wait if another run is already
      working in it.
    * `:message_id` -- the `Lagrange.Engine.Message` the run was sent as, settled
      `started` by the admission. Optional.
    * `:project_plan_id` -- the project-plan revision the run works against
      from its start. Optional.
  """
  @callback start_run(thread_id :: String.t(), instruction :: String.t(), opts()) ::
              {:ok, RunView.t()} | {:error, term()}

  @doc """
  A thread's runs and their emitted events, oldest first.

  `:thread` -- the thread, already read with this scope. Optional; the
  thread is read when it is absent or another one.

  `:recent` -- how many of the latest runs come with their events. Older
  runs come `unread?`, with none. All of them by default.

  `:only` -- the run ids to return; the rest of the thread is left out.

  `:archived` -- a compacted run comes with its whole archived stream rather
  than its kept rows (`agents/FR-431`). Off by default.

  `:lineage` -- a fork's history starts with its source's runs through the
  fork point, each `source?`. Off by default.
  """
  @callback thread_history(thread_id :: String.t(), opts()) ::
              {:ok, [run_history()]} | {:error, term()}

  @doc """
  A thread's most recent run, without its events.

  `{:ok, nil}` is a thread that has never had a run -- the ordinary state of a
  new conversation, and deliberately not an error. A caller that cannot tell
  *no run* from *unreadable* would have to treat both as "nothing is running",
  which is the answer that lets a second run start on a busy thread.
  """
  @callback latest_run(thread_id :: String.t(), opts()) ::
              {:ok, RunView.t() | nil} | {:error, term()}

  @doc """
  The most recent run of each of several threads, keyed by thread id, without
  events.

  A thread with no run has no key, and neither does a thread the scope cannot
  read: the runs are filtered by their own policy, not refused thread by
  thread. ⚠️ So this is a **display** read, for a caller that already holds
  threads it read under the same scope -- the rail's status chips. A caller
  deciding whether a run may start asks `c:latest_run/2`, which tells *no run*
  from *unreadable*.
  """
  @callback latest_runs(thread_ids :: [String.t()], opts()) ::
              {:ok, %{String.t() => RunView.t()}} | {:error, term()}

  @doc """
  Subscribes the calling process to a run and returns its history to date.

  History comes back **in the return value**, not as messages, so a consumer
  cannot start rendering live events before it has the events they follow. Live
  events then arrive as this adapter's own transport messages, which the
  consumer passes to `absorb/2`.

  ## Options

    * `:scope` (required)
    * `:after_seq` -- the last `seq` the consumer already has. A reconnect
      passes what it saw; a first connection passes nothing.
  """
  @callback subscribe(run_id :: String.t(), opts()) ::
              {:ok, Subscription.t(), [EventView.t()]} | {:error, term()}

  @doc "Closes a subscription. Idempotent -- closing a closed one is `:ok`."
  @callback unsubscribe(Subscription.t()) :: :ok

  @doc """
  Turns one of this adapter's transport messages into an event, or ignores it.

  ⚠️ `:ignore` covers *this message is not mine*, which is the common case in a
  process that also receives other things. It is not an error and must not be
  reported as one.
  """
  @callback decode_message(Subscription.t(), message :: term()) ::
              {:ok, EventView.t()} | :ignore

  @doc """
  Supplies a decision to a run suspended at a gate.

  Refuses an expired or already-decided gate **distinguishably** from an open
  one -- naming the state found, not `{:error, :invalid}`.
  """
  @callback supply_decision(run_id :: String.t(), decision :: map(), opts()) ::
              {:ok, RunView.t()} | {:error, term()}

  @doc """
  Cancels a run and reports the resulting cancelled state.
  """
  @callback cancel_run(run_id :: String.t(), opts()) :: {:ok, RunView.t()} | {:error, term()}

  @doc """
  Deletes a thread, cancelling any run in progress for it.

  Returns the runs that were cancelled, so a caller can tell *nothing was
  running* from *three things were stopped* -- which an `:ok` cannot.
  """
  @callback delete_thread(thread_id :: String.t(), opts()) ::
              {:ok, %{thread_id: String.t(), cancelled: [RunView.t()]}} | {:error, term()}

  @doc """
  The bound adapter.

  ⚠️ Read at call time, so a test run can exercise both adapters with the same
  checks.
  """
  @spec impl() :: module()
  def impl do
    :lagrange_engine
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:adapter, Lagrange.Engine.Port.Live)
  end

  @doc "See `c:start_run/3`. A refusal is a `Refused` (`engine/FR-547`)."
  @spec start_run(String.t(), String.t(), opts()) :: {:ok, RunView.t()} | {:error, Refused.t()}
  def start_run(thread_id, instruction, opts \\ []) do
    case impl().start_run(thread_id, instruction, opts) do
      {:error, error} -> {:error, Refused.from(error)}
      started -> started
    end
  end

  @doc """
  Sends the run `run_id` the signal `name` with `payload` (`engine/FR-547`).
  A run already over refuses it with `:run_finished` and its state
  (`engine/FR-547`), also when it ended between this read and the
  engine's lock: `:ok` means the signal was written (`engine/FR-572`).
  """
  @spec signal(String.t(), atom(), map(), opts()) :: :ok | {:error, Refused.t()}
  def signal(run_id, name, payload, opts) do
    with {:ok, run} <- Lagrange.Engine.get_run(run_id, opts),
         :ok <- running(run),
         :ok <- Lagrange.Engine.Flow.Signals.deliver(run.id, name, payload) do
      :ok
    else
      {:error, error} -> {:error, Refused.from(error)}
    end
  end

  @doc """
  Queues `role`'s stage of the chat run `run_or_id` with `input`, its
  recorded handoff; `role` may be a `{role, pass}` step. The options are
  the stage worker's: `:attempt`, `:pass`, `:generation`, `:tries`,
  `:schedule_in` and `:resume`.
  """
  @spec enqueue_stage(
          Lagrange.Engine.Run.t() | String.t(),
          atom() | {atom(), atom() | nil},
          map(),
          keyword()
        ) ::
          {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue_stage(run_or_id, role, input \\ %{}, opts \\ []),
    do: StageWorker.enqueue(run_or_id, role, input, opts)

  @doc "The Oban worker that runs a chat run's stages, for a test that performs or lists its jobs."
  @spec stage_worker() :: module()
  def stage_worker, do: StageWorker

  @doc "Takes one of the tenant's run slots for `run`, or `{:error, :at_capacity}` at the tenant's cap."
  @spec claim_slot(Lagrange.Engine.Run.t(), keyword()) :: :ok | {:error, term()}
  def claim_slot(run, opts), do: Admission.claim(run, opts)

  @doc "Takes one of the tenant's run slots for `run` past the cap, as a resuming run does."
  @spec occupy_slot(Lagrange.Engine.Run.t(), keyword()) :: :ok | {:error, term()}
  def occupy_slot(run, opts), do: Admission.occupy(run, opts)

  @doc "The tenant's run slots: its cap and its running runs, made on first use."
  @spec slots(Ash.UUID.t(), keyword()) ::
          {:ok, Lagrange.Engine.TenantAdmission.t()} | {:error, term()}
  def slots(tenant_id, opts), do: Admission.open(tenant_id, opts)

  defp running(%{state: state}) do
    if state in RunView.terminal_states(),
      do: {:error, Refused.exception(reason: :run_finished, detail: state)},
      else: :ok
  end

  @doc "See `c:thread_history/2`."
  @spec thread_history(String.t(), opts()) :: {:ok, [run_history()]} | {:error, term()}
  def thread_history(thread_id, opts \\ []), do: impl().thread_history(thread_id, opts)

  @doc "See `c:latest_run/2`."
  @spec latest_run(String.t(), opts()) :: {:ok, RunView.t() | nil} | {:error, term()}
  def latest_run(thread_id, opts \\ []), do: impl().latest_run(thread_id, opts)

  @doc "See `c:latest_runs/2`."
  @spec latest_runs([String.t()], opts()) ::
          {:ok, %{String.t() => RunView.t()}} | {:error, term()}
  def latest_runs(thread_ids, opts \\ []), do: impl().latest_runs(thread_ids, opts)

  @doc "See `c:subscribe/2`."
  @spec subscribe(String.t(), opts()) ::
          {:ok, Subscription.t(), [EventView.t()]} | {:error, term()}
  def subscribe(run_id, opts \\ []), do: impl().subscribe(run_id, opts)

  @doc false
  @spec supply_decision(String.t(), map(), opts()) :: {:ok, RunView.t()} | {:error, term()}
  def supply_decision(run_id, decision, opts \\ []),
    do: impl().supply_decision(run_id, decision, opts)

  @doc "See `c:cancel_run/2`."
  @spec cancel_run(String.t(), opts()) :: {:ok, RunView.t()} | {:error, term()}
  def cancel_run(run_id, opts \\ []), do: impl().cancel_run(run_id, opts)

  @doc "See `c:delete_thread/2`."
  @spec delete_thread(String.t(), opts()) ::
          {:ok, %{thread_id: String.t(), cancelled: [RunView.t()]}} | {:error, term()}
  def delete_thread(thread_id, opts \\ []), do: impl().delete_thread(thread_id, opts)

  @doc """
  Closes a subscription, through the adapter that opened it.

  ⚠️ Dispatched on `subscription.adapter` rather than on `impl/0`. A
  subscription outlives a configuration change, and closing it against a
  different adapter would silently leak the real one.
  """
  @spec unsubscribe(Subscription.t()) :: :ok
  def unsubscribe(%Subscription{adapter: adapter} = subscription),
    do: adapter.unsubscribe(subscription)

  @doc """
  Offers one received message to a subscription.

  Returns the events that are now deliverable **in order**, which may be none
  (a duplicate, another run's event, or one held back waiting on an earlier
  one) or several (an earlier one arrived and released the ones queued behind
  it).

      receive do
        message ->
          case AgentRuns.absorb(subscription, message) do
            {:ok, subscription, events} -> render(events)
            :ignore -> :ok
          end
      end
  """
  @spec absorb(Subscription.t(), term()) :: {:ok, Subscription.t(), [EventView.t()]} | :ignore
  def absorb(%Subscription{adapter: adapter} = subscription, message) do
    case adapter.decode_message(subscription, message) do
      {:ok, %EventView{} = event} -> Subscription.absorb(subscription, event)
      :ignore -> :ignore
    end
  end
end
