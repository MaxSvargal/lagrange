defmodule Lagrange.Hosting.Workers.ColdStartWorker do
  @moduledoc """
  Starts one environment's sandbox because a request arrived for it.

  ## Why the start is a job and not the plug's own work

  the product's cold-start plug must answer immediately, and the start
  cannot: `Lagrange.Hosting.Lifecycle.start_sandbox/2` polls for
  reachability for up to 30 s inside the caller's process. A request that waited
  for it would hold a web connection for half a minute to deliver a page whose
  entire content is "come back shortly".

  ## ⚠️ Oban's uniqueness is the herd control, and it is the only one that works

  A hostname that wakes gets requested by a browser, its favicon, its
  stylesheets and whatever else the page pulls -- N requests within a few
  milliseconds, all seeing `:stopped`, all wanting to start the same sandbox.

  A check-then-act in the plug ("is it already `:starting`?") does not stop
  that: every one of those requests reads the state before any of them has
  changed it. Uniqueness has to be enforced where the requests actually
  serialize, which is Postgres. `unique` below makes the second and subsequent
  inserts return the existing job, so N requests produce **one** start -- the
  spec scenario "concurrent requests while the state is `:starting` produce one
  start and N identical 503s", enforced by a unique index rather than by
  timing.

  The window is `period: :infinity` over the `:incomplete` states, so
  uniqueness lasts exactly as long as the job does: a start that is queued or
  running deduplicates, and one that has completed or been discarded does not
  block the next cold start of the same environment an hour later.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_cold_start,
    max_attempts: 1,
    unique: [
      period: :infinity,
      fields: [:worker, :args],
      keys: [:environment_id, :owed, :visitor],
      # `:incomplete` rather than the four states written out. Oban warns that
      # a hand-written list omits `:suspended` -- and a suspended start is
      # exactly a start still owed, so a second insert must join it rather than
      # queue a duplicate.
      states: :incomplete
    ]

  alias Lagrange.Hosting.Routing.EdgePush
  alias Lagrange.Hosting.GatewayBackend
  alias Lagrange.Hosting.Interface
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.StartGate
  alias Lagrange.Hosting.Wakes

  require Ash.Query
  require Logger

  @owed_attempts 20
  @visitor_attempts 5
  @pin_window_s 60
  @max_backoff_s 300
  @host_causes [:mechanism_error, :host_unreachable, :timeout]

  @doc "The recorded failure reasons that belong to the host, not the tenant (`sandbox/FR-296`)."
  @spec host_causes() :: [atom()]
  def host_causes, do: @host_causes

  @doc """
  Asks for `environment_id`'s sandbox to be started, and returns without
  waiting.

  `{:ok, job}` whether this call created the start or joined one already in
  flight -- the caller answers the requester identically either way.

  `priority:` orders the start and its application start: 1, a visitor's
  wake, by default; `Lagrange.Hosting.BootRecovery` asks for 3. Either waits
  its turn at `Lagrange.Hosting.StartGate`. A host-cause failure is retried,
  with `visitor: true` up to #{@visitor_attempts} attempts and with `owed: true`
  up to #{@owed_attempts} (`sandbox/FR-296`, `sandbox/FR-313`); any other start
  takes one.
  `pin: true` runs it only on this node for #{@pin_window_s} s, so a draining
  release cannot adopt a sandbox that stops with it.
  """
  @spec request(String.t(), keyword()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def request(environment_id, opts \\ []) when is_binary(environment_id) do
    priority = Keyword.get(opts, :priority, 1)

    args =
      %{
        "environment_id" => environment_id,
        "owed" => opts[:owed],
        "visitor" => opts[:visitor],
        "node" => opts[:pin] && to_string(node())
      }
      |> Map.reject(fn {_key, value} -> value in [nil, false] end)

    attempts =
      cond do
        args["owed"] -> @owed_attempts
        args["visitor"] -> @visitor_attempts
        true -> 1
      end

    args
    |> new(priority: priority, max_attempts: attempts)
    |> Oban.insert()
  end

  @doc "The records left `failed` by a host cause, on `mechanism`, or on any when `nil`."
  @spec host_failures(atom() | nil) :: [struct()]
  def host_failures(mechanism \\ nil) do
    SandboxRecord
    |> Ash.Query.filter(state == :failed and failure_reason in ^@host_causes)
    |> then(fn query ->
      if mechanism, do: Ash.Query.filter(query, mechanism == ^mechanism), else: query
    end)
    |> read_failed()
  end

  defp read_failed(query), do: Ash.read!(query, authorize?: false)

  # A release before `sandbox/FR-302` filed a refused host capability as the
  # tenant's `:resource_cap`; only its detail still says what happened.
  @doc false
  @spec refile_host_refusals() :: non_neg_integer()
  def refile_host_refusals do
    SandboxRecord
    |> Ash.Query.filter(
      state == :failed and failure_reason == :resource_cap and
        contains(failure_detail, "capability_unavailable")
    )
    |> read_failed()
    |> Enum.map(fn record ->
      Ash.update(record, %{reason: :mechanism_error, detail: record.failure_detail},
        action: :mark_failed,
        authorize?: false
      )
    end)
    |> Enum.count(&match?({:ok, _record}, &1))
  end

  @doc """
  Lists the host-cause `failed` records whose compute is gone, and with
  `apply?` queues an owed start for each (the product's release task).
  """
  @spec relaunch_report(boolean()) :: {:ok, String.t()}
  def relaunch_report(apply?) do
    lost =
      Enum.filter(host_failures(), fn record ->
        match?(
          {:ok, status} when status in [:absent, :stopped, :provisioned],
          Interface.sandbox_status(record)
        )
      end)

    if apply?, do: queue_owed(lost)
    verb = if apply?, do: "relaunched", else: "failed by the host"

    lines =
      for record <- lost, do: "#{record.id} #{record.environment_ref} #{record.failure_reason}"

    {:ok, Enum.join(["#{length(lost)} sandboxes #{verb}" | lines], "\n")}
  end

  defp queue_owed(records) do
    for record <- records,
        {:ok, _job} <- [request(record.environment_ref, owed: true, priority: 3)],
        do: record.environment_ref
  end

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(Integer.pow(2, attempt + 2), @max_backoff_s)

  @doc """
  Starts `environment_id`'s sandbox ahead of a request when it is an on-demand
  development preview that stands stopped (`sandbox/FR-301`). Anything else is
  left as it is.
  """
  @spec warm(String.t()) :: :ok
  def warm(environment_id) when is_binary(environment_id) do
    with {:ok, %{purpose: :development, availability_mode: :on_demand}} <-
           Ash.get(Lagrange.Hosting.Environment, environment_id, authorize?: false),
         {:ok, %{state: :stopped}} <-
           Interface.sandbox_for_environment(environment_id) do
      request(environment_id, priority: 2)
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"environment_id" => environment_id} = args} = job) do
    if pinned_elsewhere?(job),
      do: {:snooze, 5},
      else: StartGate.run(job, :sandbox, fn -> start(environment_id, args, job) end)
  end

  defp pinned_elsewhere?(%Oban.Job{args: %{"node" => pinned}, inserted_at: inserted_at}) do
    pinned != to_string(node()) and
      DateTime.diff(DateTime.utc_now(), inserted_at) < @pin_window_s
  end

  defp pinned_elsewhere?(_job), do: false

  defp start(environment_id, args, job) do
    wake = Wakes.from_job(job)

    result =
      GatewayBackend.start_sandbox(environment_id,
        application_start: {:queue, job.priority, wake}
      )

    # ⚠️ After every start, not only one that worked: a success moved the
    # sandbox to a new port the edge must dial now, and a failure left a dead
    # port the edge must stop dialing.
    EdgePush.push(environment_id)

    case result do
      {:ok, _state} ->
        Wakes.sandbox_running(environment_id, wake)
        relaunch_neighbours(environment_id)
        :ok

      {:error, reason} ->
        Logger.warning("cold start of #{environment_id} failed: #{inspect(reason)}")
        settle_failure(environment_id, reason, args, job)
    end
  end

  defp relaunch_neighbours(environment_id) do
    case Interface.sandbox_for_environment(environment_id) do
      {:ok, %{mechanism: mechanism}} when not is_nil(mechanism) ->
        mechanism |> host_failures() |> queue_owed()

      _none ->
        []
    end
  end

  # A start with attempts left goes back to `starting` and errors so Oban
  # retries it; one without is `:ok`: `Lifecycle` already recorded the
  # failure, and an error would block waking the environment for the unique
  # window.
  defp settle_failure(environment_id, reason, args, job) do
    case Interface.sandbox_for_environment(environment_id) do
      {:ok, record} -> settle(record, reason, Map.get(args, "owed", false), job)
      {:error, _not_found} -> :ok
    end
  end

  defp settle(record, reason, owed?, job) do
    cond do
      not host_cause?(record, owed?) ->
        if owed?, do: mark_failed(record, :resource_cap), else: :ok

      job.attempt < job.max_attempts ->
        Ash.update(record, %{}, action: :retry_start, authorize?: false)
        {:error, reason}

      true ->
        mark_failed(record, record.failure_reason || :mechanism_error)
    end
  end

  defp host_cause?(%{state: :failed, failure_reason: cause}, _owed?), do: cause in @host_causes
  defp host_cause?(record, true), do: Interface.sandbox_status(record) != {:ok, :unknown}
  defp host_cause?(_record, false), do: false

  defp mark_failed(%{state: :failed}, _cause), do: :ok

  defp mark_failed(record, cause) do
    Ash.update(record, %{reason: cause}, action: :mark_failed, authorize?: false)
    :ok
  end
end
