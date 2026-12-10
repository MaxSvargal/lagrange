defmodule Lagrange.Hosting.Beam.Placements do
  @moduledoc """
  Places BEAM sandboxes on gateways and records the starts that waited for
  capacity (`sandbox/FR-279`).

  A sandbox of a placed mechanism reserves the memory its environment uses
  (`Lagrange.Hosting.Beam.Reservation`, never above its cap) on the available
  gateway with the most free memory, and records one active placement, in one
  transaction. While no gateway is available at all, sandboxes launch on the
  platform's own host as before placement existed.

  Both the in-process mechanism and the gateway client are placed by default.
  A gateway client's sandbox runs under a host's gateway, not under this node,
  and outlives a platform restart: `register_local/0` keeps its placement and
  places a running one that has none. It goes to a remote gateway whose link
  is ready first and to the local gateway only when no remote one has room
  (`sandbox/FR-337`, `Lagrange.Hosting.Beam.Links`); a start that a remote
  gateway has memory for waits out its launch limit there; an eviction for it stops
  sandboxes on a remote gateway first and on the local one only when that
  freed no room. An in-process sandbox runs in this node's host, so it is
  placed on the local gateway only.

  A start that found no room stays `:starting`, queues
  `Lagrange.Hosting.Workers.AwaitCapacity`, and writes a `:start` operation record
  whose detail is `wait_detail/0`; the capacity view counts the days that hold
  one. A released placement or an admitted gateway wakes the waits.

  A gateway takes at most `:launch_limit` launches at once (2 unless set,
  `nil` for none). A launch is an active placement whose
  record reads `:starting`, or one whose record reads `:running` within ten
  seconds of its placement, the window the memory stall share averages over.
  A gateway at the limit has no room for a start, and the answered launch
  wakes the waits at its window's end (`launched/1`).

  A browser run has no sandbox record and binds a directory on this host, so
  `admit/3` places it on the local gateway only, waiting there for room
  (`sandbox/FR-283`). Its holder renews the placement's lease; `release_dead/0`
  releases a placement whose record is settled or whose lease expired
  (`sandbox/FR-307`).
  """
  @moduledoc tier: :public

  require Ash.Expr
  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.Beam.Eviction
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Reservation
  alias Lagrange.Hosting.Beam.SandboxSample
  alias Lagrange.Hosting.Beam.Slice
  alias Lagrange.Hosting.Beam.WorkspaceHome
  alias Lagrange.Hosting.Beam.WorkspaceHomes
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Workers.AwaitCapacity

  @wait_detail "waiting_for_capacity"
  @cookie_ref "peer:stdio"
  @default_mechanisms [ExSandbox.Mechanism.Beam, ExSandbox.Mechanism.Gateway]
  @outliving [ExSandbox.Mechanism.Gateway]
  @admission_wait_ms :timer.minutes(15)
  @first_backoff_ms 500
  @max_backoff_ms 10_000
  @reservation_floor_mb 256
  @reservation_headroom 0.25
  @cold_start_allowance_mb 512
  @pressure_limit 10.0
  @launch_limit 2
  @launch_window_ms 10_000
  @lease_ttl_ms 90_000
  @start_withdraw_after_ms :timer.minutes(15)
  @mib 1024 * 1024

  @doc "The operation-record detail of a start that waited for capacity."
  @spec wait_detail() :: String.t()
  def wait_detail, do: @wait_detail

  @doc "Whether sandboxes of `mechanism` are placed on gateways."
  @spec placed?(module()) :: boolean()
  def placed?(mechanism), do: mechanism in mechanisms()

  @doc """
  Places `sandbox` and answers it, or `{:error, :no_capacity}` when no
  available gateway has room for its cap.
  A sandbox already placed keeps its placement.
  """
  @spec place(module(), ExSandbox.Sandbox.t()) ::
          {:ok, ExSandbox.Sandbox.t()} | {:error, :no_capacity | term()}
  def place(mechanism, %ExSandbox.Sandbox{} = sandbox) do
    cond do
      not placed?(mechanism) -> {:ok, sandbox}
      placed_on(sandbox.id) -> {:ok, sandbox}
      not any_available?() -> {:ok, sandbox}
      true -> reserve(mechanism, sandbox)
    end
  end

  @doc """
  Places `sandbox` on the local gateway, reserving its reservation (with no
  environment, its template's readings, or its cap with none; `sandbox/FR-322`)
  or the gateway's whole total when that is larger, and waits while the gateway
  has no room,
  up to `opts[:wait_ms]` or else `:admission_wait_ms`. Answers the holder of
  the reservation, which `discharge/1` or the caller's exit releases, or `nil`
  when nothing is placed.
  """
  @spec admit(module(), ExSandbox.Sandbox.t(), keyword()) ::
          {:ok, pid() | nil} | {:error, term()}
  def admit(mechanism, %ExSandbox.Sandbox{} = sandbox, opts \\ []) do
    case placed?(mechanism) && local_gateway() do
      %Gateway{memory_total_mb: total} = gateway ->
        memory_mb = min(reservation_mb(sandbox), total)

        wait_ms = Keyword.get_lazy(opts, :wait_ms, &admission_wait_ms/0)

        deadline = System.monotonic_time(:millisecond) + wait_ms

        case reserve_after_sweep(sandbox.id, memory_mb, deadline) do
          {:ok, _gateway} ->
            hold(self(), sandbox.id, reading_key(sandbox))

          {:error, :no_capacity} = refused ->
            log_refusal(gateway, sandbox.id, memory_mb)
            refused

          error ->
            error
        end

      _unplaced ->
        {:ok, nil}
    end
  end

  @doc "Releases the reservation `admit/3` answered."
  @spec discharge(pid() | nil) :: :ok
  def discharge(nil), do: :ok

  def discharge(holder) do
    ref = Process.monitor(holder)
    send(holder, :discharge)

    receive do
      {:DOWN, ^ref, :process, _pid, _reason} -> :ok
    end
  end

  @doc "Releases `sandbox_id`'s active placement and returns its cap to the gateway."
  @spec release(module(), String.t(), non_neg_integer() | nil) :: :ok
  def release(_mechanism, sandbox_id, memory_mb) do
    release_active(sandbox_id, memory_mb)
    :ok
  end

  defp release_active(sandbox_id, memory_mb) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^sandbox_id and active == true)
    |> Ash.Query.load(:gateway)
    |> Ash.read!(authorize?: false)
    |> Enum.each(&release_placement(&1, &1.memory_mb || memory_mb(memory_mb)))
  end

  @doc """
  Releases every active placement on `gateway_id`, returning each cap, and
  answers the released sandboxes' ids.
  """
  @spec release_gateway(Ecto.UUID.t()) :: [String.t()]
  def release_gateway(gateway_id) do
    placements =
      Placement
      |> Ash.Query.filter(gateway_id == ^gateway_id and active == true)
      |> Ash.Query.load(:gateway)
      |> Ash.read!(authorize?: false)

    records = records(Enum.map(placements, & &1.sandbox_id))

    for placement <- placements do
      cap = memory_mb(get_in(records, [placement.sandbox_id, :cap]))
      release_placement(placement, placement.memory_mb || cap)
      placement.sandbox_id
    end
  end

  @doc """
  Registers and admits the platform's own host as the gateway with no launch
  target, then releases the placements no sandbox outlived: a restart of the
  platform node ends every `:peer` sandbox, local or remote. A gateway client's
  sandbox outlives it, so its placement is kept, and each
  such `:running` sandbox with no placement is placed on the local gateway
  without the capacity check, as `refit/4` raises a reservation. Without a
  placed mechanism it only releases the placements whose holder is gone.
  """
  @spec register_local() :: :ok
  def register_local do
    with [mechanism | _] <- registered_mechanisms(),
         {:ok, gateway} <- upsert_local(mechanism) do
      kept = outliving_stacks()
      release_ended(kept)
      adopt_running(gateway, kept)
      admit_local(gateway)
    else
      [] ->
        :ok

      {:error, reason} ->
        Logger.error("hosting: the local gateway was not registered: #{inspect(reason)}")
    end

    release_dead()
    :ok
  end

  @doc """
  Releases every active placement whose sandbox record is settled, or which has
  no record and was not renewed within `:lease_ttl_ms`, and answers how many
  (`sandbox/FR-307`).
  """
  @spec release_dead() :: non_neg_integer()
  def release_dead do
    placements =
      Placement
      |> Ash.Query.filter(active == true)
      |> Ash.Query.load(:gateway)
      |> Ash.read!(authorize?: false)

    records = records(Enum.map(placements, & &1.sandbox_id))
    expired_before = lease_cutoff()

    Enum.count(placements, fn placement ->
      case holder_gone(placement, records, expired_before) do
        false ->
          false

        why ->
          release_dead(placement, records, why, still_expired(placement, records, expired_before))
      end
    end)
  end

  @doc """
  Withdraws each start that has waited in `:starting` longer than
  `:start_withdraw_after_ms` (15 minutes unless set) when no request reached
  its record in that time or no wait is queued for it, cancelling its wait, and
  answers how many (`sandbox/FR-323`). A waiting start holds no placement.
  """
  @spec withdraw_stale_starts() :: non_neg_integer()
  def withdraw_stale_starts do
    bound_ms = Keyword.get(config(), :start_withdraw_after_ms, @start_withdraw_after_ms)
    cutoff = DateTime.add(DateTime.utc_now(), -bound_ms, :millisecond)
    waiting = AwaitCapacity.waiting_ids()

    SandboxRecord
    |> Ash.Query.filter(
      state == :starting and state_changed_at < ^cutoff and
        not (not is_nil(last_request_at) and last_request_at > ^cutoff and id in ^waiting)
    )
    |> Ash.read!(authorize?: false)
    |> Enum.count(&withdraw_start(&1, unasked_since(&1, cutoff)))
  end

  defp unasked_since(record, cutoff),
    do: if(asked_since?(record, cutoff), do: nil, else: cutoff)

  defp still_unasked(changeset, nil), do: changeset

  defp still_unasked(changeset, cutoff),
    do:
      Ash.Changeset.filter(
        changeset,
        Ash.Expr.expr(is_nil(last_request_at) or last_request_at <= ^cutoff)
      )

  defp asked_since?(%{last_request_at: nil}, _cutoff), do: false
  defp asked_since?(%{last_request_at: at}, cutoff), do: DateTime.after?(at, cutoff)

  defp withdraw_start(record, unasked_since) do
    result =
      Ash.transact([SandboxRecord], fn ->
        with {:ok, withdrawn} <-
               record
               |> Ash.Changeset.for_update(:withdraw_start, %{}, authorize?: false)
               |> Ash.Changeset.filter(Ash.Expr.expr(state == :starting))
               |> still_unasked(unasked_since)
               |> Ash.update() do
          :ok = AwaitCapacity.cancel(record.id)
          {:ok, withdrawn}
        end
      end)

    case result do
      {:ok, _withdrawn} ->
        Logger.info(
          "hosting: withdrew #{record.id}'s start, waiting since #{record.state_changed_at}"
        )

        true

      {:error, _moved_on} ->
        false
    end
  end

  defp release_dead(placement, records, why, unless_renewed) do
    memory_mb = placement.memory_mb || memory_mb(get_in(records, [placement.sandbox_id, :cap]))
    released? = release_placement(placement, memory_mb, unless_renewed)

    if released? do
      Logger.warning(
        "hosting: released #{memory_mb}MB that #{placement.sandbox_id} held on " <>
          "#{placement.gateway.node_name} since #{placement.placed_at}: #{why}"
      )
    end

    released?
  end

  defp still_expired(%Placement{sandbox_id: id}, records, expired_before) do
    if Map.has_key?(records, id), do: nil, else: expired_before
  end

  @doc """
  Sets each gateway's reserved memory to the sum of its active placements
  under the gateway's row lock, logging any drift it corrects (`sandbox/FR-309`).
  """
  @spec recount() :: :ok
  def recount do
    Gateway
    |> Ash.read!(authorize?: false)
    |> Enum.each(&recount_gateway(&1.id))
  end

  defp recount_gateway(gateway_id) do
    Ash.transact([Gateway, Placement], fn ->
      gateway =
        Gateway
        |> Ash.Query.filter(id == ^gateway_id)
        |> Ash.Query.lock("FOR UPDATE")
        |> Ash.read_one!(authorize?: false)

      held =
        Placement
        |> Ash.Query.filter(gateway_id == ^gateway_id and active == true)
        |> Ash.sum!(:memory_mb, authorize?: false)
        |> Kernel.||(0)

      if gateway && gateway.memory_reserved_mb != held do
        Logger.warning(
          "hosting: gateway #{gateway.node_name} reserved #{gateway.memory_reserved_mb}MB " <>
            "while its placements hold #{held}MB; corrected by " <>
            "#{gateway.memory_reserved_mb - held}MB"
        )

        gateway
        |> Ash.Changeset.for_update(:recount, %{memory_reserved_mb: held}, authorize?: false)
        |> Ash.update!()
      end
    end)

    :ok
  end

  defp holder_gone(%Placement{sandbox_id: id} = placement, records, expired_before) do
    case Map.fetch(records, id) do
      {:ok, %{state: state}} ->
        state in AshSandbox.RegistryTemplate.settled_states() && "its record reads #{state}"

      :error ->
        (expired_before != nil and DateTime.before?(placement.updated_at, expired_before)) &&
          "its lease expired at #{DateTime.add(placement.updated_at, lease_ttl_ms(), :millisecond)}"
    end
  end

  defp records(sandbox_ids) do
    case for(id <- sandbox_ids, {:ok, uuid} <- [Ecto.UUID.cast(id)], do: uuid) do
      [] ->
        %{}

      ids ->
        SandboxRecord
        |> Ash.Query.filter(id in ^ids)
        |> Ash.Query.select([:id, :state, :memory_limit_mb])
        |> Ash.read!(authorize?: false)
        |> Map.new(&{&1.id, %{state: &1.state, cap: &1.memory_limit_mb}})
    end
  end

  defp lease_ttl_ms, do: Keyword.get(config(), :lease_ttl_ms, @lease_ttl_ms)

  defp lease_cutoff do
    case lease_ttl_ms() do
      :infinity -> nil
      ttl -> DateTime.add(DateTime.utc_now(), -ttl, :millisecond)
    end
  end

  defp renew_every_ms do
    case lease_ttl_ms() do
      :infinity -> :infinity
      ttl -> max(div(ttl, 3), 1)
    end
  end

  @doc """
  Whether an available gateway has room for `memory_mb`, or for what a sandbox
  record's placement would reserve (`sandbox/FR-320`), and is below its launch
  limit.
  """
  @spec room_for?(SandboxRecord.t() | non_neg_integer() | nil) :: boolean()
  def room_for?(%SandboxRecord{id: id, memory_limit_mb: limit}),
    do: room_for?(reservation_mb(id, limit))

  def room_for?(memory_mb) do
    query =
      Gateway
      |> Ash.Query.for_read(:with_capacity_for, %{memory_mb: memory_mb(memory_mb)},
        authorize?: false
      )
      |> scoped(:any)

    case launch_limit() do
      nil ->
        Ash.exists?(query)

      limit ->
        query |> Ash.Query.filter(id not in ^Map.keys(at_launch_limit(limit))) |> Ash.exists?()
    end
  end

  @doc "How long a start or a build waits for room before it gives up."
  @spec admission_wait_ms() :: non_neg_integer()
  def admission_wait_ms, do: Keyword.get(config(), :admission_wait_ms, @admission_wait_ms)

  @doc """
  Stops idle sandboxes until `record`'s start has memory (`sandbox/FR-325`).
  Answers whether it stopped any.
  """
  @spec make_room(SandboxRecord.t()) :: boolean()
  def make_room(%SandboxRecord{id: id, memory_limit_mb: limit, mechanism: mechanism}) do
    memory_mb = reservation_mb(id, limit)

    resolved =
      if is_atom(mechanism) and mechanism != nil, do: Lagrange.Hosting.Registry.resolve(mechanism)

    Enum.reduce_while(scopes(resolved), false, fn scope, false ->
      cond do
        Eviction.fits?(memory_mb, scope) -> {:halt, false}
        Eviction.make_room(memory_mb, scope, id) != [] -> {:halt, true}
        true -> {:cont, false}
      end
    end)
  end

  @doc """
  Wakes the capacity waits once `sandbox_id`'s launch has answered: at once
  when its placement is older than the launch window, else at the window's
  end, when its slot frees.
  """
  @spec launched(String.t()) :: :ok
  def launched(sandbox_id) do
    with limit when is_integer(limit) <- launch_limit(),
         %Placement{placed_at: %DateTime{} = at} <- active_placement(sandbox_id) do
      ends = DateTime.add(at, launch_window_ms(), :millisecond)

      if DateTime.after?(ends, DateTime.utc_now()),
        do: AwaitCapacity.wake_at(ends),
        else: AwaitCapacity.wake()
    else
      _unlimited_or_unplaced -> :ok
    end
  end

  @doc """
  The seconds until the first answered launch's window ends, at least one and
  at most `default`; `default` when no launch holds a slot by its window.
  """
  @spec recheck_in(pos_integer()) :: pos_integer()
  def recheck_in(default) do
    window_ms = launch_window_ms()
    now = DateTime.utc_now()
    since = DateTime.add(now, -window_ms, :millisecond)

    placements =
      Placement
      |> Ash.Query.filter(active == true and placed_at > ^since)
      |> Ash.read!(authorize?: false)

    records = records(Enum.map(placements, & &1.sandbox_id))

    placements
    |> Enum.filter(&match?(%{state: :running}, records[&1.sandbox_id]))
    |> Enum.map(
      &DateTime.diff(DateTime.add(&1.placed_at, window_ms, :millisecond), now, :millisecond)
    )
    |> Enum.min(fn -> default * 1000 end)
    |> then(&(&1 |> div(1000) |> Kernel.+(1) |> max(1) |> min(default)))
  end

  @doc "Queues the start of `sandbox_id` for when a gateway has room."
  @spec await(String.t()) :: :ok | {:error, term()}
  def await(sandbox_id) do
    with {:ok, _job} <- AwaitCapacity.await(sandbox_id), do: :ok
  end

  defdelegate waiting?(sandbox_id), to: AwaitCapacity
  defdelegate waiting_ids(), to: AwaitCapacity

  @doc """
  The capacity reading the host status prints (`deployment/FR-429`): each
  gateway's status, total and reserved memory, the starts waiting for room,
  the age of the oldest wait in seconds, and the hold in seconds.
  """
  @spec capacity() :: %{
          gateways: [map()],
          waiting: non_neg_integer(),
          oldest_wait_s: non_neg_integer() | nil,
          hold_s: non_neg_integer()
        }
  def capacity do
    gateways =
      Gateway
      |> Ash.Query.sort(node_name: :asc)
      |> Ash.read!(authorize?: false)
      |> Enum.map(
        &%{
          node_name: &1.node_name,
          status: &1.status,
          memory_total_mb: &1.memory_total_mb,
          memory_reserved_mb: &1.memory_reserved_mb
        }
      )

    {waiting, since} = AwaitCapacity.waits_since()

    %{
      gateways: gateways,
      waiting: waiting,
      oldest_wait_s: since && max(DateTime.diff(DateTime.utc_now(), since), 0),
      hold_s: div(admission_wait_ms(), 1000)
    }
  end

  @doc """
  `capacity/0` as tab-separated lines: `gateway NAME STATUS TOTAL RESERVED`
  per gateway, then `waiting COUNT OLDEST_S HOLD_S` (`-` for no wait).
  """
  @spec capacity_lines() :: String.t()
  def capacity_lines do
    %{gateways: gateways, waiting: waiting, oldest_wait_s: oldest, hold_s: hold} = capacity()

    gateway_lines =
      Enum.map(gateways, fn gateway ->
        Enum.join(
          [
            "gateway",
            gateway.node_name,
            gateway.status,
            gateway.memory_total_mb || 0,
            gateway.memory_reserved_mb || 0
          ],
          "\t"
        )
      end)

    Enum.join(gateway_lines ++ [Enum.join(["waiting", waiting, oldest || "-", hold], "\t")], "\n")
  end

  @doc "Whether any start waited for capacity on `day` (UTC)."
  @spec waited_on?(Date.t()) :: boolean()
  def waited_on?(%Date{} = day) do
    from = DateTime.new!(day, ~T[00:00:00], "Etc/UTC")
    to = DateTime.add(from, 1, :day)

    OperationRecord
    |> Ash.Query.filter(
      action == :start and failure_detail == ^@wait_detail and occurred_at >= ^from and
        occurred_at < ^to
    )
    |> Ash.exists?(authorize?: false)
  end

  defp reserve(mechanism, sandbox) do
    record =
      case Ash.get(SandboxRecord, sandbox.id, authorize?: false) do
        {:ok, record} -> record
        _ -> nil
      end

    gate = if match?(%{state: :starting}, record), do: :launch, else: :none
    key = if mechanism in @outliving, do: workspace_key(sandbox, record)

    case home_scopes(key, scopes(mechanism)) do
      :moving ->
        {:error, :no_capacity}

      {claim, scopes} ->
        case reserve_or_evict(sandbox.id, reservation_mb(sandbox), scopes, gate, claim) do
          {:ok, gateway} ->
            warn_local_home(gateway, claim, scopes)
            {:ok, sandbox}

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  # A workspace's home belongs on a remote gateway; the platform's own is the
  # emergency fallback.
  defp warn_local_home(%Gateway{launch_target: nil}, claim, scopes) when is_binary(claim) do
    reason =
      if :remote in scopes,
        do: "no remote gateway has room for it",
        else: "no gateway link routes, so only the platform gateway is tried"

    Logger.warning("hosting: homes a workspace on the platform gateway, #{claim}: #{reason}")
  end

  defp warn_local_home(_gateway, _claim, _scopes), do: :ok

  # The scopes a start of `mechanism` reserves in, in order (`sandbox/FR-337`).
  defp scopes(mechanism) do
    if mechanism in @outliving and Links.routing?(), do: [:remote, :local], else: [:local]
  end

  # A workspace with a home starts only there and waits while it moves; one
  # without a home claims the gateway it starts on (`sandbox/FR-1558`).
  defp home_scopes(nil, scopes), do: {nil, scopes}

  defp home_scopes(key, scopes) do
    case WorkspaceHomes.home_row(key) do
      nil -> {key, scopes}
      %WorkspaceHome{state: :moving} -> :moving
      %WorkspaceHome{gateway_id: gateway_id} -> {nil, [{:gateway, gateway_id}]}
    end
  end

  # `<tenant>/workspaces/<environment>` of the sandbox's workspace path, else
  # of its record's owner and environment.
  defp workspace_key(%ExSandbox.Sandbox{workspace_path: path}, _record) when is_binary(path),
    do: Lagrange.Storage.Backend.workspace_key(path)

  defp workspace_key(_sandbox, %SandboxRecord{owner_ref: owner, environment_ref: environment})
       when is_binary(owner) and owner != "" and is_binary(environment) and environment != "",
       do: Path.join([owner, "workspaces", environment])

  defp workspace_key(_sandbox, _record), do: nil

  # The first scope with room takes the start. A remote gateway with memory
  # for it but at its launch limit keeps it waiting (`sandbox/FR-343`). With
  # no room, idle sandboxes are stopped in each scope in turn and the start
  # tried there once more (`sandbox/FR-325`).
  defp reserve_or_evict(sandbox_id, memory_mb, scopes, gate, claim) do
    scopes
    |> Enum.reduce_while({:error, :no_capacity}, fn scope, refused ->
      case reserve(sandbox_id, memory_mb, scope, gate, claim) do
        {:error, :no_capacity} ->
          if scope != :local and Eviction.fits?(memory_mb, scope),
            do: {:halt, {:error, :launching}},
            else: {:cont, refused}

        answer ->
          {:halt, answer}
      end
    end)
    |> case do
      {:error, :no_capacity} = refused ->
        evict_in(sandbox_id, memory_mb, scopes, gate, claim, refused)

      {:error, :launching} ->
        {:error, :no_capacity}

      answer ->
        answer
    end
  end

  defp evict_in(_sandbox_id, _memory_mb, [], _gate, _claim, refused), do: refused

  defp evict_in(sandbox_id, memory_mb, [scope | rest], gate, claim, refused) do
    with [_ | _] <- Eviction.make_room(memory_mb, scope, sandbox_id),
         {:ok, _gateway} = placed <- reserve(sandbox_id, memory_mb, scope, gate, claim) do
      placed
    else
      _no_room -> evict_in(sandbox_id, memory_mb, rest, gate, claim, refused)
    end
  end

  defp reservation_mb(%ExSandbox.Sandbox{} = sandbox) do
    case environment_id(sandbox.id) do
      nil -> measured_mb(template_key(sandbox.template_ref), memory_mb(sandbox.memory_limit_mb))
      environment_id -> reservation_mb(environment_id, sandbox.memory_limit_mb, :environment)
    end
  end

  defp reservation_mb(id, limit) do
    case environment_id(id) do
      nil -> memory_mb(limit)
      environment_id -> reservation_mb(environment_id, limit, :environment)
    end
  end

  defp reservation_mb(environment_id, limit, :environment),
    do:
      Reservation.amount_mb(
        Reservation.p95_bytes(environment_id),
        memory_mb(limit),
        reservation_config()
      )

  defp measured_mb(nil, cap), do: cap

  defp measured_mb(key, cap) do
    case Reservation.p95_bytes(key) do
      nil -> cap
      p95 -> Reservation.amount_mb(p95, cap, reservation_config())
    end
  end

  @doc """
  The key a sandbox with no environment keeps its readings against: one per
  template, so every browser run on an image shares them (`sandbox/FR-322`).
  """
  @spec template_key(String.t() | nil) :: Ecto.UUID.t() | nil
  def template_key(nil), do: nil

  def template_key(ref) do
    <<raw::binary-size(16), _rest::binary>> = :crypto.hash(:sha256, "template:" <> ref)
    Ecto.UUID.load!(raw)
  end

  defp environment_id(sandbox_id) do
    with {:ok, %{environment_ref: ref}} when is_binary(ref) <-
           Ash.get(SandboxRecord, sandbox_id, authorize?: false),
         {:ok, uuid} <- Ecto.UUID.cast(ref) do
      uuid
    else
      _ -> nil
    end
  end

  defp reservation_config do
    config = config()

    %{
      floor_mb: Keyword.get(config, :reservation_floor_mb, @reservation_floor_mb),
      headroom: Keyword.get(config, :reservation_headroom, @reservation_headroom),
      allowance_mb: Keyword.get(config, :cold_start_allowance_mb, @cold_start_allowance_mb)
    }
  end

  @doc """
  Fits `placement`'s reservation, and its gateway's, to what its environment's
  readings call for, never below `peak_mb`, without the capacity check; the
  sandbox is not stopped (`sandbox/FR-288`). A reservation made with no
  readings, such as one adopted on boot, falls to the readings once they exist.
  `placement` carries its `:gateway`.
  """
  @spec refit(Placement.t(), Ecto.UUID.t(), non_neg_integer() | nil, non_neg_integer()) :: :ok
  def refit(
        %Placement{memory_mb: reserved, gateway: gateway} = placement,
        environment_id,
        cap_mb,
        peak_mb
      )
      when is_integer(reserved) do
    fitted =
      environment_id
      |> Reservation.p95_bytes()
      |> Reservation.amount_mb(memory_mb(cap_mb), reservation_config())
      |> max(peak_mb)

    if fitted != reserved, do: resize(placement, gateway, reserved, fitted)
    :ok
  end

  def refit(_placement, _environment_id, _cap_mb, _peak_mb), do: :ok

  @deprecated "Use refit/4. Removed after 2026-12-31."
  @spec grow(Placement.t(), non_neg_integer()) :: :ok
  def grow(%Placement{memory_mb: reserved, gateway: gateway} = placement, memory_mb)
      when is_integer(reserved) and memory_mb > reserved do
    resize(placement, gateway, reserved, memory_mb)
    :ok
  end

  def grow(_placement, _memory_mb), do: :ok

  defp resize(placement, gateway, reserved, memory_mb) do
    Ash.transact([Placement, Gateway], fn ->
      placement
      |> Ash.Changeset.for_update(:resize, %{memory_mb: memory_mb}, authorize?: false)
      |> Ash.update!()

      gateway
      |> Ash.Changeset.for_update(:grow, %{memory_mb: memory_mb - reserved}, authorize?: false)
      |> Ash.update!()
    end)

    case Ash.get!(Gateway, gateway.id, authorize?: false) do
      %Gateway{memory_reserved_mb: held, memory_total_mb: total} = grown when held > total ->
        Logger.warning(
          "hosting: gateway #{grown.node_name} reserves #{held}MB of #{total}MB and takes no new sandbox"
        )

      _within_total ->
        :ok
    end
  end

  @doc "Sets `gateway`'s total to `memory_mb` through its registration."
  @spec set_total(Gateway.t(), non_neg_integer()) :: :ok | {:error, term()}
  def set_total(%Gateway{} = gateway, memory_mb) do
    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: gateway.node_name,
        launch_target: gateway.launch_target,
        max_sandboxes: gateway.max_sandboxes,
        memory_total_mb: memory_mb,
        hardening_available: gateway.hardening_available
      },
      authorize?: false,
      upsert?: true,
      upsert_identity: :unique_node_name,
      upsert_fields: [:memory_total_mb]
    )
    |> Ash.create()
    |> case do
      {:ok, _gateway} -> :ok
      {:error, _} = error -> error
    end
  end

  defp reserve_after_sweep(sandbox_id, memory_mb, deadline) do
    with {:error, :no_capacity} <- reserve(sandbox_id, memory_mb, :local) do
      release_dead()
      reserve_local(sandbox_id, memory_mb, deadline, @first_backoff_ms)
    end
  end

  defp log_refusal(gateway, sandbox_id, memory_mb) do
    held =
      Placement
      |> Ash.Query.filter(gateway_id == ^gateway.id and active == true)
      |> Ash.read!(authorize?: false)

    oldest =
      held
      |> Enum.map(& &1.placed_at)
      |> Enum.reject(&is_nil/1)
      |> Enum.min(DateTime, fn -> "none" end)

    Logger.warning(
      "hosting: no room for #{sandbox_id} (#{memory_mb}MB) on gateway #{gateway.node_name}: " <>
        "#{length(held)} active placements hold #{Enum.sum_by(held, &(&1.memory_mb || 0))}MB " <>
        "of #{gateway.memory_total_mb}MB, the oldest placed #{oldest}"
    )
  end

  defp reserve_local(sandbox_id, memory_mb, deadline, backoff) do
    case reserve(sandbox_id, memory_mb, :local) do
      {:error, :no_capacity} ->
        if System.monotonic_time(:millisecond) < deadline do
          Process.sleep(backoff)
          reserve_local(sandbox_id, memory_mb, deadline, min(backoff * 2, @max_backoff_ms))
        else
          {:error, :no_capacity}
        end

      result ->
        result
    end
  end

  defp reserve(sandbox_id, memory_mb, scope, gate \\ :launch, claim \\ nil) do
    case past_local_pressure(scope) do
      :none ->
        {:error, :no_capacity}

      scope ->
        Ash.transact([Gateway, Placement, WorkspaceHome], fn ->
          case candidate(memory_mb, scope, gate) do
            nil -> nil
            gateway -> gateway |> place_on(sandbox_id, memory_mb) |> claim_home(claim)
          end
        end)
        |> case do
          {:ok, nil} -> {:error, :no_capacity}
          result -> result
        end
    end
  end

  defp claim_home(gateway, nil), do: gateway

  defp claim_home(gateway, key) do
    WorkspaceHome
    |> Ash.Changeset.for_create(:claim, %{workspace: key, gateway_id: gateway.id},
      authorize?: false
    )
    |> Ash.create!()

    gateway
  end

  defp past_local_pressure(:remote), do: :remote
  defp past_local_pressure({:gateway, _id} = scope), do: scope

  defp past_local_pressure(scope) do
    with limit when is_number(limit) <- Keyword.get(config(), :pressure_limit, @pressure_limit),
         {:ok, share} when share > limit <- Slice.pressure() do
      Logger.info(
        "hosting: the local gateway takes no start, its sandbox slice or host stalled on " <>
          "memory #{share}% of the last 10 s (limit #{limit}%)"
      )

      if scope == :any, do: :remote, else: :none
    else
      _ -> scope
    end
  end

  defp place_on(gateway, sandbox_id, memory_mb) do
    gateway
    |> Ash.Changeset.for_update(:reserve_memory, %{memory_mb: memory_mb}, authorize?: false)
    |> Ash.update!()

    Placement
    |> Ash.Changeset.for_create(
      :place,
      %{
        sandbox_id: sandbox_id,
        gateway_id: gateway.id,
        cookie_ref: @cookie_ref,
        memory_mb: memory_mb
      },
      authorize?: false
    )
    |> Ash.create!()

    gateway
  end

  # Released here, in its own process, so a caller killed mid-run (an Oban
  # timeout) does not keep its reservation until the next boot.
  defp hold(owner, sandbox_id, key) do
    Task.Supervisor.start_child(Lagrange.TaskSupervisor, fn ->
      ref = Process.monitor(owner)
      await_release(ref, sandbox_id, key, renew_every_ms())
      release_active(sandbox_id, 0)
    end)
  end

  defp await_release(ref, sandbox_id, key, renew_ms) do
    receive do
      :discharge -> :ok
      {:DOWN, ^ref, :process, _pid, _reason} -> :ok
    after
      renew_ms ->
        renew(sandbox_id)
        sample(sandbox_id, key)
        await_release(ref, sandbox_id, key, renew_ms)
    end
  end

  defp reading_key(%ExSandbox.Sandbox{} = sandbox),
    do: if(environment_id(sandbox.id), do: nil, else: template_key(sandbox.template_ref))

  defp sample(_sandbox_id, nil), do: :ok

  defp sample(sandbox_id, key) do
    with %Gateway{} = gateway <- local_gateway(),
         {:ok, peak_bytes} <- Slice.read_peak(gateway, sandbox_id) do
      SandboxSample
      |> Ash.Changeset.for_create(:record, %{environment_id: key, peak_bytes: peak_bytes},
        authorize?: false
      )
      |> Ash.create()
    end

    :ok
  end

  defp renew(sandbox_id) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^sandbox_id and active == true)
    |> Ash.bulk_update!(:renew, %{},
      strategy: [:atomic, :stream],
      return_errors?: true,
      authorize?: false
    )

    :telemetry.execute([:lagrange, :hosting, :placement, :renewed], %{count: 1}, %{
      sandbox_id: sandbox_id
    })
  rescue
    error ->
      Logger.warning(
        "hosting: #{sandbox_id}'s lease was not renewed, retrying: #{Exception.message(error)}"
      )
  end

  defp local_gateway do
    Gateway
    |> Ash.Query.filter(
      is_nil(launch_target) and status == :available and hardening_available == true
    )
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
  end

  defp candidate(memory_mb, scope, gate) do
    query =
      Gateway
      |> Ash.Query.for_read(:with_capacity_for, %{memory_mb: memory_mb}, authorize?: false)
      |> scoped(scope)
      |> Ash.Query.lock("FOR UPDATE")

    case gate == :launch && launch_limit() do
      limit when is_integer(limit) ->
        # Every candidate is locked before the launches are counted, so two
        # starts count the same gateway one after the other.
        locked = Ash.read!(query)
        full = at_launch_limit(limit)
        log_full(locked, full, limit)

        query
        |> Ash.Query.filter(id not in ^Map.keys(full))
        |> Ash.Query.limit(1)
        |> Ash.read_one!()

      _ungated ->
        query |> Ash.Query.limit(1) |> Ash.read_one!()
    end
  end

  defp log_full(gateways, full, limit) do
    Enum.each(gateways, fn gateway ->
      case Map.fetch(full, gateway.id) do
        {:ok, count} ->
          Logger.info(
            "hosting: gateway #{gateway.node_name} takes no start, #{count} launches are " <>
              "under way (limit #{limit})"
          )

        :error ->
          :ok
      end
    end)
  end

  # The gateways with `limit` launches or more under way, each with its count.
  # A launch is an active placement whose record reads `:starting`, or
  # `:running` within the launch window of the placement.
  defp at_launch_limit(limit) do
    placements =
      Placement
      |> Ash.Query.filter(active == true)
      |> Ash.read!(authorize?: false)

    records = records(Enum.map(placements, & &1.sandbox_id))
    since = launch_since()

    counts =
      Enum.reduce(placements, %{}, fn placement, counts ->
        if launching?(placement, records, since),
          do: Map.update(counts, placement.gateway_id, 1, &(&1 + 1)),
          else: counts
      end)

    for {gateway_id, count} <- counts, count >= limit, into: %{}, do: {gateway_id, count}
  end

  defp launch_since, do: DateTime.add(DateTime.utc_now(), -launch_window_ms(), :millisecond)

  defp launching?(placement, records, since) do
    case records[placement.sandbox_id] do
      %{state: :starting} -> true
      %{state: :running} -> in_window?(placement, since)
      _settled_or_none -> false
    end
  end

  defp in_window?(%Placement{placed_at: %DateTime{} = at}, since), do: DateTime.after?(at, since)
  defp in_window?(_placement, _since), do: false

  defp launch_limit, do: Keyword.get(config(), :launch_limit, @launch_limit)

  defp launch_window_ms, do: Keyword.get(config(), :launch_window_ms, @launch_window_ms)

  defp active_placement(sandbox_id) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^sandbox_id and active == true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
  end

  @type scope :: :any | :local | :remote | {:gateway, Ash.UUID.t()}

  @doc false
  @spec scoped(Ash.Query.t(), scope()) :: Ash.Query.t()
  def scoped(query, :local), do: Ash.Query.filter(query, is_nil(launch_target))

  def scoped(query, :remote),
    do: Ash.Query.filter(query, not is_nil(launch_target) and id in ^Links.ready_ids())

  def scoped(query, {:gateway, id}),
    do:
      Ash.Query.filter(
        query,
        id == ^id and (is_nil(launch_target) or id in ^Links.ready_ids())
      )

  def scoped(query, :any),
    do: Ash.Query.filter(query, is_nil(launch_target) or id in ^Links.ready_ids())

  defp placed_on(sandbox_id) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^sandbox_id and active == true)
    |> Ash.exists?(authorize?: false)
  end

  defp any_available? do
    Gateway
    |> Ash.Query.filter(status == :available)
    |> Ash.exists?(authorize?: false)
  end

  defp release_placement(placement, memory_mb, renewed_before \\ nil) do
    {:ok, released?} =
      Ash.transact([Placement, Gateway], fn ->
        Placement
        |> Ash.Query.filter(id == ^placement.id and active == true)
        |> not_renewed_since(renewed_before)
        |> Ash.Query.lock("FOR UPDATE")
        |> Ash.read_one!(authorize?: false)
        |> case do
          nil ->
            false

          current ->
            current
            |> Ash.Changeset.for_update(:release, %{}, authorize?: false)
            |> Ash.update!()

            placement.gateway
            |> Ash.Changeset.for_update(:release_memory, %{memory_mb: memory_mb},
              authorize?: false
            )
            |> Ash.update!()

            true
        end
      end)

    if released?, do: AwaitCapacity.wake()
    released?
  end

  defp not_renewed_since(query, nil), do: query
  defp not_renewed_since(query, cutoff), do: Ash.Query.filter(query, updated_at < ^cutoff)

  defp release_all do
    Gateway
    |> Ash.read!(authorize?: false)
    |> Enum.each(&release_gateway(&1.id))
  end

  defp outliving_stacks do
    for {stack, mechanism} <- Lagrange.Hosting.Registry.mechanisms(),
        mechanism in @outliving and placed?(mechanism),
        do: stack
  end

  defp release_ended([]), do: release_all()

  defp release_ended(kept) do
    placements =
      Placement
      |> Ash.Query.filter(active == true)
      |> Ash.Query.load(:gateway)
      |> Ash.read!(authorize?: false)

    records =
      SandboxRecord
      |> Ash.Query.filter(id in ^Enum.map(placements, & &1.sandbox_id))
      |> Ash.Query.select([:id, :mechanism, :memory_limit_mb])
      |> Ash.read!(authorize?: false)
      |> Map.new(&{&1.id, &1})

    Enum.each(placements, fn placement ->
      record = Map.get(records, placement.sandbox_id)

      unless record && record.mechanism in kept do
        cap = if record, do: memory_mb(record.memory_limit_mb), else: 0
        release_placement(placement, placement.memory_mb || cap)
      end
    end)
  end

  defp adopt_running(_gateway, []), do: :ok

  defp adopt_running(gateway, kept) do
    placed =
      for %{sandbox_id: id} <-
            Placement
            |> Ash.Query.filter(active == true)
            |> Ash.Query.select([:sandbox_id])
            |> Ash.read!(authorize?: false),
          {:ok, uuid} <- [Ecto.UUID.cast(id)],
          do: uuid

    SandboxRecord
    |> Ash.Query.filter(state == :running and mechanism in ^kept and id not in ^placed)
    |> Ash.Query.select([:id, :memory_limit_mb])
    |> Ash.read!(authorize?: false)
    |> Enum.each(&adopt(gateway, &1))
  end

  defp adopt(gateway, record) do
    memory_mb = reservation_mb(record.id, record.memory_limit_mb)

    Ash.transact([Gateway, Placement], fn ->
      Placement
      |> Ash.Changeset.for_create(
        :place,
        %{
          sandbox_id: record.id,
          gateway_id: gateway.id,
          cookie_ref: @cookie_ref,
          memory_mb: memory_mb
        },
        actor: Actor.platform()
      )
      |> Ash.create!()

      gateway
      |> Ash.Changeset.for_update(:grow, %{memory_mb: memory_mb}, authorize?: false)
      |> Ash.update!()
    end)

    Logger.info(
      "hosting: placed running sandbox #{record.id} (#{memory_mb}MB), which had no placement, " <>
        "on gateway #{gateway.node_name}"
    )
  end

  defp memory_mb(nil), do: 0
  defp memory_mb(mb) when is_integer(mb), do: mb

  defp upsert_local(mechanism) do
    {:ok, host} = :inet.gethostname()
    config = config()

    Gateway
    |> Ash.Changeset.for_create(
      :register,
      %{
        node_name: to_string(host),
        launch_target: nil,
        max_sandboxes: Keyword.get(config, :local_max_sandboxes, 64),
        memory_total_mb: Keyword.get_lazy(config, :local_memory_mb, &local_memory_mb/0),
        hardening_available: ExSandbox.Capability.satisfied?(mechanism.required_capabilities())
      },
      authorize?: false,
      upsert?: true,
      upsert_identity: :unique_node_name,
      upsert_fields: [:memory_total_mb, :max_sandboxes, :hardening_available]
    )
    |> Ash.create()
  end

  defp admit_local(%Gateway{status: :available}), do: AwaitCapacity.wake()
  defp admit_local(%Gateway{status: :draining}), do: :ok

  defp admit_local(gateway) do
    case gateway
         |> Ash.Changeset.for_update(:mark_available, %{}, authorize?: false)
         |> Ash.update() do
      {:ok, _gateway} ->
        AwaitCapacity.wake()

      {:error, error} ->
        Logger.warning("hosting: the local gateway was not admitted: #{inspect(error)}")
    end
  end

  defp local_memory_mb do
    with {:ok, reading} <- Slice.read(%{launch_target: nil, memory_total_mb: 0}),
         total when total > 0 <- Slice.total_bytes(reading) do
      div(total, @mib)
    else
      _ -> memtotal_share_mb()
    end
  end

  defp memtotal_share_mb do
    with {:ok, meminfo} <- File.read("/proc/meminfo"),
         [_, kb] <- Regex.run(~r/^MemTotal:\s+(\d+) kB/m, meminfo) do
      div(String.to_integer(kb) * 5, 16 * 1024)
    else
      _ -> 4096
    end
  end

  defp registered_mechanisms do
    for stack <- Lagrange.Hosting.Registry.stacks(),
        mechanism = Lagrange.Hosting.Registry.fetch!(stack),
        placed?(mechanism),
        do: mechanism
  end

  defp mechanisms, do: Keyword.get(config(), :mechanisms, @default_mechanisms)

  defp config, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
end
