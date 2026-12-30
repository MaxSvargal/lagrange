defmodule Gatehouse.HeavyRun do
  @moduledoc """
  Heavy runs on this machine take turns (`testing/FR-935`): a full suite, a
  push gate, a Molecule scenario or an image build. A run holds a seat, a
  loopback port the kernel frees when its holder dies: one seat unless
  `GATEHOUSE_HEAVY_RUNS` names more, the ports below the first, two apart. A
  record beside the port names the holder for a waiter; the port alone
  decides. A light run, such as `mix precommit`, takes no seat.

  `hold/2` is a whole run, `turn/2` one scenario or image build and `slot/2` a
  test lane's seat (`testing/FR-901`); turns take slots past the lane slots
  (`testing/FR-1094`). `GATEHOUSE_HEAVY_PORT` moves the first seat, for a test.
  A run first refuses below the Docker VM's free-disk floor
  (`Gatehouse.HeavyRun.DockerDisk`, `testing/FR-945`). Under
  `GATEHOUSE_HOST_HEAVY_RUNS` a run alone then takes one of that many seats
  shared by every product on the host, from `GATEHOUSE_HOST_HEAVY_PORT` (47000)
  down, their records in `/tmp` (`testing/FR-1231`).
  """

  alias Gatehouse.{Budget, Config, FailFast, Seat}
  alias Gatehouse.HeavyRun.{Board, Bound, DockerDisk, Records, Turns}

  @port 47_047
  @port_env "GATEHOUSE_HEAVY_PORT"
  @inside_env "GATEHOUSE_HEAVY_RUN"
  @runs_env "GATEHOUSE_HEAVY_RUNS"
  @slots_env "GATEHOUSE_MACHINE_SLOTS"
  @wait_env "GATEHOUSE_HEAVY_WAIT_MS"
  @seat_env "GATEHOUSE_MACHINE_SLOT"
  @retry_ms 1_000
  @note_every_ms 60_000
  # The seats `hold/3` holds in this process, newest first, for `away/2`.
  @held {__MODULE__, :held}

  # A whole run, waiting for the port: its OS children are inside it and do
  # not wait on it. With `root:` it records its wait for the port as a `wait`
  # event `on: heavy_run` (`coding-loop/FR-169`). With `GATEHOUSE_HEAVY_WAIT_MS`
  # (or the `:heavy_wait_ms` override) the wait ends after that many ms
  # (`coding-loop/FR-012`): it records the wait with `ran_out`, then calls
  # `ran_out:` with a message, or exits 75. `mix gatehouse.heavy` is its door.
  @doc false
  @spec hold(String.t(), (-> result), keyword()) :: result when result: term()
  def hold(label, fun, opts \\ []) do
    if inside() != nil do
      fun.()
    else
      opts = Keyword.put_new_lazy(opts, :limit, &wait_limit/0)

      Process.put(:gatehouse_waiting, true)
      phase(label, "asks for a heavy seat")

      locked(seats(), label, Keyword.merge(opts, order: true, held: true), fn token ->
        phase(label, "has the heavy lock")

        host_seat(label, Keyword.put(opts, :held, true), fn ->
          Process.delete(:gatehouse_waiting)
          phase(label, "has its host seat")
          DockerDisk.check!()
          phase(label, "checked the Docker disk, starts")
          System.put_env(@inside_env, token)
          bound = Bound.start(label, opts[:root] || Gatehouse.Config.root())

          try do
            fun.()
          after
            Bound.stop(bound)
            System.delete_env(@inside_env)
          end
        end)
      end)
    end
  end

  @doc """
  Runs `fun` once a turn is free: inside a run, one of the run's turn slots
  (`Gatehouse.HeavyRun.Turns.count/0`, `testing/FR-1094`), the first the
  port after its seat and the rest above the lane slots; alone, a seat. Every
  turn first refuses below the Docker VM's free-disk floor. Once the push gate
  it runs in is red, a turn not yet taken is `:cancelled` and `fun` does not run
  (`testing/FR-1123`).
  """
  @spec turn(String.t(), (-> result)) :: result | :cancelled when result: term()
  def turn(label, fun) do
    if inside = inside() do
      locked(turn_ports(elem(inside, 0)), label, [stop: &FailFast.red/0], fn _token ->
        DockerDisk.check!()
        fun.()
      end)
    else
      locked(seats(), label, [stop: &FailFast.red/0], fn _token ->
        host_seat(label, [], fn ->
          DockerDisk.check!()
          fun.()
        end)
      end)
    end
  end

  @doc """
  Takes a free seat and a free host seat for `label` without waiting, for
  the queue's admission (`Gatehouse.HeavyRun.Queue`): the token marks the
  run's children, and `release` frees both. When none is free it names the
  first busy seat (`testing/FR-1414`): the account's first seat, or the
  first host seat when only the host seats are all held. With `since:`, the
  run's enqueue time in Unix microseconds, a gate run of `hold/3` that began
  to wait before it goes first: `{:behind, label}` names it
  (`testing/FR-1449`).
  """
  @spec admit(String.t(), keyword()) ::
          {:ok, String.t(), (-> :ok)} | {:busy, pos_integer()} | {:behind, String.t()}
  def admit(label, opts \\ []) do
    with :ok <- in_order(opts[:since]),
         {:ok, seat} <- admit_seat(),
         do: admit_on(seat, label, %{})
  end

  @doc """
  Takes a seat for `label` beside a holder that leaves its seat idle
  (`testing/FR-1512`), as `admit/1` answers with that holder's record, or
  `:none`. With the guest port the seats hold one run more than their count,
  so one guest runs at a time; under a host bound it needs a free host seat.
  """
  @spec admit_guest(String.t()) :: {:ok, String.t(), (-> :ok), map()} | :none
  def admit_guest(label) do
    ports = seats() ++ [guest_port()]

    with {_port, holder} <- Enum.find(Records.held(), &(elem(&1, 0) in ports and idle?(&1))),
         {_socket, _port} = seat <- Enum.find_value(ports, &seize/1),
         {:ok, token, release} <- admit_on(seat, label, %{guest: true}) do
      {:ok, token, release, holder}
    else
      _ -> :none
    end
  end

  defp idle?({port, record}), do: record != nil and Board.idle?(port, record)

  defp admit_on({socket, port}, label, extra) do
    with {:ok, host} <- admit_host(socket) do
      token = Records.write(port, label, extra)
      host_port = host && elem(host, 1)
      if host_port, do: Records.write(host_port, label)

      {:ok, token,
       fn ->
         for {held, at} <- [{socket, port}, host], held do
           File.rm(Records.path(at))
           :gen_tcp.close(held)
         end

         :ok
       end}
    end
  end

  defp in_order(nil), do: :ok

  defp in_order(since) do
    case Enum.find(Seat.waiters(seat_opts()), &(&1["scope"] == scope() and arrived(&1) < since)) do
      nil -> :ok
      waiter -> {:behind, waiter["label"] || "a gate run"}
    end
  end

  defp admit_seat do
    case Enum.find_value(open(seats()), &seize/1) do
      nil -> {:busy, if(alone?(), do: guest_port(), else: hd(seats()))}
      seat -> {:ok, seat}
    end
  end

  defp admit_host(socket) do
    case Records.host_seats() do
      [] ->
        {:ok, nil}

      ports ->
        case Enum.find_value(ports, &seize/1) do
          nil ->
            :gen_tcp.close(socket)
            {:busy, hd(ports)}

          host ->
            {:ok, host}
        end
    end
  end

  @doc """
  Runs `fun`, a part of a whole run that runs on another seat, with the
  run's seats given up meanwhile (`testing/FR-1448`): a run that waits on
  another machine holds none of this one's. `label` names the part in the
  line it prints. After `fun` the run takes its seats again in arrival
  order, as `hold/3` first took them, so a run admitted meanwhile goes
  first. Outside a seat `hold/3` took in this process it only runs `fun`.
  """
  @spec away(String.t(), (-> result)) :: result when result: term()
  def away(label, fun) do
    case Process.get(@held, []) do
      [] ->
        fun.()

      held ->
        for seat <- held, do: give_up(seat)
        System.delete_env(@inside_env)
        ports = Enum.map_join(Enum.reverse(held), ", ", &Integer.to_string(&1.port))
        IO.puts(:stderr, "heavy run: #{label} runs on another seat; seat #{ports} free meanwhile")

        try do
          fun.()
        after
          take_back(Enum.reverse(held), label)
        end
    end
  end

  defp give_up(seat) do
    File.rm(Records.path(seat.port))
    :gen_tcp.close(seat.socket)
  end

  # The product seat first, in arrival order, then the host seats, as `hold/3`.
  defp take_back(seats, label) do
    clock = fn -> System.monotonic_time(:millisecond) end

    taken =
      for {seat, index} <- Enum.with_index(seats) do
        ticket = if index == 0, do: join(seat.label)

        wait = %{
          clock: clock,
          started: clock.(),
          limit: nil,
          sleep: &Process.sleep/1,
          ticket: ticket,
          stop: fn -> nil end
        }

        {socket, port} = taking(seat.ports, label, wait)
        token = Records.write(port, seat.label)
        if index == 0, do: System.put_env(@inside_env, token)
        %{seat | socket: socket, port: port}
      end

    Process.put(@held, Enum.reverse(taken))
    :ok
  end

  defp hold_seat(ports, socket, port, label) do
    ref = make_ref()
    seat = %{ref: ref, ports: ports, socket: socket, port: port, label: label}
    Process.put(@held, [seat | Process.get(@held, [])])
    ref
  end

  # The seat `ref` names as it is now, `away/2` having taken it again
  # perhaps on another port; it leaves the held list.
  defp unhold(ref) do
    {[seat], rest} = Enum.split_with(Process.get(@held, []), &(&1.ref == ref))
    Process.put(@held, rest)
    {seat.socket, seat.port}
  end

  @doc false
  @spec inside?() :: boolean()
  def inside?, do: inside() != nil

  @doc """
  Whether a whole run started now would wait for its seats
  (`testing/FR-1318`): outside a run, no seat of this product is free, a
  live run waits before it, or every host seat is held. It looks at each
  seat and takes none.
  """
  @spec waits?() :: boolean()
  def waits? do
    inside() == nil and
      (Enum.any?(Seat.waiters(seat_opts()), &(&1["scope"] == scope())) or
         not Enum.any?(open(seats()), &free?/1) or host_full?())
  end

  @doc """
  Whether `admit/1` would find a seat and a host seat now
  (`testing/FR-1408`). It looks at each seat and takes none.
  """
  @spec seat_free?() :: boolean()
  def seat_free?, do: Enum.any?(open(seats()), &free?/1) and not host_full?()

  defp host_full? do
    case Records.host_seats() do
      [] -> false
      ports -> not Enum.any?(ports, &free?/1)
    end
  end

  defp free?(port) do
    case listen(port) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        true

      {:error, _reason} ->
        false
    end
  end

  @doc false
  @spec record_wait(Path.t(), String.t(), non_neg_integer()) :: :ok
  def record_wait(root, label, ms), do: waited(root, label, ms)

  defp phase(label, text) do
    if Gatehouse.Config.env("GATEHOUSE_PHASE_LOG") == "1",
      do: IO.puts(:stderr, "heavy run: #{label} #{text}")
  end

  # ⚠️ Taken after the product's seat, so no run holds a host seat while it waits for its
  # own product; its wait is recorded by the product seat's alone.
  defp host_seat(label, opts, fun) do
    case Records.host_seats() do
      [] -> fun.()
      ports -> locked(ports, label, Keyword.delete(opts, :root), fn _token -> fun.() end)
    end
  end

  @doc """
  Runs `fun` holding one of the machine's test lane slots, waiting while
  every one is held (`testing/FR-901`). The slots are the first
  `machine_slots/0` loopback ports after the heavy-run ports. An unpinned
  waiter may use recovered capacity within the span while keeping its
  original lane plan (`testing/FR-9180`).
  Unless the count is pinned, a slot waits while free memory is under the
  reserve and another slot is held. `fun` gets the env its lane's
  process takes, which marks the seat: a lane run inside a lane, as a test
  of the runner does, takes no second slot and cannot wait on its parent.
  So the test lanes of every runner on the machine never outnumber its CPUs
  or its free memory, and the kernel frees a dead lane's seat.
  """
  @spec slot(String.t(), ([{String.t(), String.t()}] -> result)) :: result when result: term()
  def slot(label, fun), do: slot(label, fun, fn _ -> :ok end)

  @doc false
  def slot(label, fun, waiting, budget \\ []) do
    if seat = env(:machine_slot_env, @seat_env) do
      fun.([{@seat_env, seat}])
    else
      {socket, port} = acquire_slot(label, waiting, budget)

      try do
        fun.([{@seat_env, Integer.to_string(port)}])
      after
        :gen_tcp.close(socket)
      end
    end
  end

  @doc false
  def slot_ports do
    first = port() + 2
    Enum.to_list(first..(first + machine_slots() - 1))
  end

  # The turn ports start past the span, which does not move with memory.
  defp turn_ports(seat) do
    extra = Turns.count() - 1
    first = port() + 2 + slot_span() + div(port() - seat, 2) * extra
    [seat + 1 | Enum.to_list(first..(first + extra - 1)//1)]
  end

  @doc false
  def slot_span do
    case {pinned_slots(), Config.override(:machine_inputs)} do
      {nil, nil} -> System.schedulers_online()
      {nil, reader} -> reader.().cpus
      {count, _reader} -> count
    end
  end

  @doc "The machine's slots (`testing/FR-901`): the count of `machine_cap/0`."
  @spec machine_slots() :: pos_integer()
  def machine_slots, do: elem(machine_cap(), 0)

  @doc """
  The machine's slots and the bound that set them (`testing/FR-901`):
  `GATEHOUSE_MACHINE_SLOTS`, else the smaller of the schedulers and the free
  memory of the run's control group chain less the reserve over a lane's
  cost, one at least. A run sizes them once, before its own lanes take
  memory.
  """
  @spec machine_cap() :: {pos_integer(), String.t()}
  def machine_cap do
    case pinned_slots() do
      nil ->
        reader = Config.override(:machine_inputs) || (&default_inputs/0)
        key = {__MODULE__, :machine_cap, reader}

        with nil <- :persistent_term.get(key, nil) do
          cap = machine_cap(reader.())
          :persistent_term.put(key, cap)
          cap
        end

      count ->
        {count, "pinned by #{@slots_env}"}
    end
  end

  @doc false
  def machine_cap(%{cpus: cpus, available: nil}),
    do: {cpus, "cpu-bound: #{cpus} schedulers, free memory not read"}

  def machine_cap(%{cpus: cpus, available: available, reserve: reserve, cost: cost}) do
    memory = max(div(max(available - reserve, 0), cost), 1)

    if memory < cpus,
      do:
        {memory,
         "mem-bound: #{gb(available)} free - #{gb(reserve)} reserve / #{gb(cost)} per lane"},
      else: {cpus, "cpu-bound: #{cpus} schedulers"}
  end

  defp pinned_slots do
    case Integer.parse(env(:machine_slots_env, @slots_env) || "") do
      {count, ""} when count > 0 -> count
      _ -> nil
    end
  end

  # An env var, or its scoped stand-in (`:unset` for none), for a test.
  defp env(seam, name) do
    case Config.override(seam) do
      nil -> Config.env(name)
      :unset -> nil
      value -> value
    end
  end

  defp machine_inputs, do: (Config.override(:machine_inputs) || (&default_inputs/0)).()

  defp default_inputs do
    memory = Budget.memory()

    %{
      cpus: System.schedulers_online(),
      available: memory.available,
      reserve: memory.reserve,
      cost: Budget.cost("lane")
    }
  end

  defp gb(bytes), do: "#{Float.round(bytes / (1024 * 1024 * 1024), 1)} GB"

  defp acquire_slot(label, waiting, budget) do
    ports = slot_ports()
    opts = Keyword.merge(seat_opts(), budget)

    case try_slot(ports, opts, nil) do
      {:wait, why} ->
        ticket = join(label, slot_scope() <> to_string(List.last(ports)), :light, opts)
        started = System.monotonic_time(:millisecond)

        try do
          waiting.(true)

          wait_note(
            "machine slots: #{label} waits, #{why} (ports #{hd(ports)}..#{List.last(ports)})"
          )

          await_slot(ports, opts, ticket)
        after
          leave(ticket)
          waiting.(false)
        end
        |> announce_slot(label, started, opts[:root])

      taken ->
        taken
    end
  end

  defp announce_slot({_socket, port} = taken, label, started, root) do
    ms = System.monotonic_time(:millisecond) - started
    waited(root, label, ms, %{"on" => "machine_slot", "port" => port})
    wait_note("machine slots: #{label} took #{port} after #{ms} ms")
    taken
  end

  defp await_slot(ports, opts, ticket) do
    Process.sleep(@retry_ms)

    run =
      case ticket do
        {request, _} -> request.run
        _ -> nil
      end

    case try_slot(ports, opts, run) do
      {:wait, _} -> await_slot(ports, opts, ticket)
      taken -> taken
    end
  end

  defp slot_scope, do: "machine slots #{port() + 2}.."

  # Reserve one compatible free port per earlier lane (testing/FR-9180).
  defp try_slot(ports, opts, run) do
    prefix = slot_scope()
    size = byte_size(prefix)
    ahead = Seat.waiters(opts) |> Enum.take_while(&(&1["run"] != run))

    limits =
      for %{"scope" => <<^prefix::binary-size(^size), last::binary>>} <- ahead,
          {port, ""} <- [Integer.parse(last)],
          do: port

    eligible = Enum.reduce(limits, ports, &reserve_one/2)

    case Enum.find_value(eligible, &free_slot/1) do
      nil when limits != [] ->
        {:wait, "earlier requests: #{length(limits)}"}

      nil ->
        recovered_slot(ports, run, opts[:lane_cost]) || {:wait, "all #{length(ports)} are held"}

      {socket, port} = taken ->
        case short(ports, port) do
          nil ->
            taken

          why ->
            :gen_tcp.close(socket)
            {:wait, why}
        end
    end
  end

  defp reserve_one(limit, ports) do
    case Enum.drop_while(ports, &(not free?(&1))) do
      [first | rest] when first <= limit -> rest
      others -> others
    end
  end

  defp recovered_slot(ports, run, measured) do
    with true <- is_binary(run) and is_nil(pinned_slots()),
         %{available: bytes} = inputs when is_integer(bytes) <- machine_inputs(),
         {count, _} when count > length(ports) <- machine_cap(inputs),
         true <- bytes - inputs.reserve >= length(ports) * inputs.cost + (measured || inputs.cost),
         %{five: five, one: one} when is_number(five) and is_number(one) <-
           Gatehouse.HeavyRun.Seat.loads(),
         ceiling = Gatehouse.HeavyRun.Seat.ceiling(),
         true <- max(five, one) < ceiling do
      Enum.find_value((List.last(ports) + 1)..(hd(ports) + count - 1), &free_slot/1)
    else
      _ -> nil
    end
  end

  # Why a slot taker under the reserve waits, nil when it may start: a
  # pinned count, free memory at or above the reserve, or no other slot held.
  defp short(ports, taken) do
    %{available: available, reserve: reserve} =
      if pinned_slots(), do: %{available: nil, reserve: 0}, else: machine_inputs()

    if is_integer(available) and available < reserve and
         Enum.any?(hd(ports)..(hd(ports) + slot_span() - 1), &(&1 != taken and not free?(&1))),
       do: "free memory #{gb(available)} is under the #{gb(reserve)} reserve"
  end

  defp free_slot(port) do
    case listen(port) do
      {:ok, socket} ->
        {socket, port}

      {:error, :eaddrinuse} ->
        nil

      {:error, reason} ->
        raise "cannot take a machine slot on port #{port}: #{:inet.format_error(reason)}"
    end
  end

  defp locked(ports, label, opts, fun) do
    clock = Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end)
    sleep = Keyword.get(opts, :sleep, &Process.sleep/1)
    ticket = if opts[:order], do: join(label)

    wait = %{
      clock: clock,
      started: clock.(),
      limit: opts[:limit],
      sleep: sleep,
      ticket: ticket,
      stop: opts[:stop] || fn -> nil end
    }

    case taking(ports, label, wait) do
      :ran_out ->
        ran_out(ports, label, opts, clock.() - wait.started)

      {:cancelled, red} ->
        IO.puts(:stderr, "#{cancelled_note()} #{label}, the gate is red in #{red}")
        :cancelled

      {socket, port} ->
        waited(opts[:root], label, clock.() - wait.started)
        token = Records.write(port, label)
        ref = if opts[:held], do: hold_seat(ports, socket, port, label)

        try do
          fun.(token)
        after
          {socket, port} = if ref, do: unhold(ref), else: {socket, port}
          File.rm(Records.path(port))
          :gen_tcp.close(socket)
        end
    end
  end

  defp taking(ports, label, wait) do
    take(ports, label, nil, wait)
  after
    leave(wait.ticket)
  end

  defp join(label), do: join(label, scope(), :heavy, seat_opts())

  defp join(label, scope, kind, opts) do
    request = Seat.request(label, kind, Keyword.put(opts, :label, label))

    case Seat.Records.join(request, scope, opts) do
      :ok ->
        {request, opts}

      {:error, reason} ->
        IO.puts(
          :stderr,
          "heavy run: cannot order waiters in #{Seat.dir(opts)} (#{inspect(reason)}); " <>
            "#{label} retries for the seat unordered"
        )

        :unordered
    end
  end

  defp first?({request, opts}),
    do: Seat.Records.first?(request, opts) and not queued_before?(request, opts)

  defp first?(_unordered), do: true

  defp queued_before?(request, opts) do
    with enqueued when is_integer(enqueued) <- Gatehouse.HeavyRun.Queue.head_enqueued(),
         %{} = own <- Enum.find(Seat.waiters(opts), &(&1["run"] == request.run)) do
      enqueued < arrived(own)
    else
      _ -> false
    end
  end

  defp arrived(%{"path" => path}), do: path |> Path.basename() |> Integer.parse() |> elem(0)

  defp leave({request, opts}), do: Seat.Records.leave(request, opts)
  defp leave(_unordered), do: :ok

  defp scope, do: "heavy-run ports #{port()}"

  @doc false
  @spec seat_opts() :: keyword()
  def seat_opts do
    {opts, _kinds} = Seat.Settings.read()
    Keyword.put_new(opts, :state, Path.join(Records.state_dir(), "gatehouse"))
  end

  defp take(ports, label, noted, wait) do
    red = wait.stop.()
    open = open(ports)

    case if(is_nil(red) and first?(wait.ticket), do: Enum.find_value(open, &seize/1)) do
      _ when is_binary(red) ->
        {:cancelled, red}

      nil ->
        if wait.limit && wait.clock.() - wait.started >= wait.limit do
          :ran_out
        else
          noted = note(if(open == [], do: [guest_port()], else: ports), label, noted)
          wait.sleep.(@retry_ms)
          take(ports, label, noted, wait)
        end

      taken ->
        taken
    end
  end

  @doc false
  # How the line of a cancelled turn starts, which the lane runner reads.
  @spec cancelled_note() :: String.t()
  def cancelled_note, do: "heavy run: not run:"

  defp ran_out(ports, label, opts, ms) do
    waited(opts[:root], label, ms, %{"ran_out" => true})
    message = "#{label} waited #{div(ms, 60_000)} min for #{holders(ports)}"

    case opts[:ran_out] do
      nil ->
        IO.puts(:stderr, "heavy run: #{message}; exiting 75")
        exit({:shutdown, 75})

      report ->
        report.(message)
    end
  end

  @doc "The heavy wait's bound in ms (`GATEHOUSE_HEAVY_WAIT_MS`), or nil when unset."
  @spec wait_limit() :: non_neg_integer() | nil
  def wait_limit do
    case Gatehouse.Config.override(:heavy_wait_ms) || Gatehouse.Config.env(@wait_env) do
      nil -> nil
      ms -> String.to_integer(to_string(ms))
    end
  end

  defp seize(port) do
    case listen(port) do
      {:ok, socket} ->
        {socket, port}

      {:error, :eaddrinuse} ->
        nil

      {:error, reason} ->
        raise "cannot take the heavy run lock on port #{port}: #{:inet.format_error(reason)}"
    end
  end

  defp waited(root, label, ms, extra \\ %{})
  defp waited(nil, _label, _ms, _extra), do: :ok

  defp waited(root, label, ms, extra) do
    data =
      Map.merge(
        %{"on" => "heavy_run", "ms" => ms, "holder" => Gatehouse.Events.key(label)},
        extra
      )

    case Gatehouse.Events.append(root, "wait", data, source: "heavy_run") do
      :ok -> :ok
      {:error, line} -> IO.puts(:stderr, "heavy run: #{line}")
    end
  end

  defp listen(port), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false, backlog: 1)

  defp note(ports, label, noted) do
    now = System.monotonic_time(:millisecond)
    holder = holders(ports)

    case noted do
      {^holder, at} when now - at < @note_every_ms ->
        noted

      _ ->
        wait_note("heavy run: #{label} is waiting for #{holder}")
        {holder, now}
    end
  end

  @doc """
  Prints `text`, a wait note of this run, on stderr (`testing/FR-1477`).
  Inside a holder it goes as a request
  `Gatehouse.HeavyRun.Bound` tells from output: waiting is not activity.
  """
  @spec wait_note(String.t()) :: :ok
  def wait_note(text) do
    leader = Process.group_leader()
    device = if Bound.watchdog?(leader), do: leader, else: :standard_error
    :io.request(device, {:put_chars, :unicode, __MODULE__, :note_chars, [text]})
    :ok
  end

  @doc false
  @spec note_chars(String.t()) :: iodata()
  def note_chars(text), do: [text, ?\n]

  defp holders(ports), do: Enum.map_join(ports, "; ", &holder/1)

  defp holder(port) do
    with %{"label" => label, "pid" => pid, "dir" => dir, "since" => since} = record <-
           Records.read(port),
         true <- alive?(pid) do
      owner = if owner = Records.owner(record), do: "#{owner}, ", else: ""
      "#{label} (pid #{pid}, #{owner}in #{dir}, since #{since})"
    else
      _ -> "a process with no record; find it with: lsof -nP -iTCP:#{port} -sTCP:LISTEN"
    end
  end

  defp alive?(pid), do: Records.alive?(pid)

  @doc false
  @spec inside() :: {pos_integer(), String.t()} | nil
  def inside, do: Enum.find_value(seats() ++ [guest_port()], &inside_at/1)

  defp inside_at(seat) do
    with token when is_binary(token) <- Gatehouse.Config.env(@inside_env),
         %{"token" => ^token} <- Records.read(seat),
         {:error, :eaddrinuse} <- listen(seat) do
      {seat, token}
    else
      {:ok, socket} ->
        :gen_tcp.close(socket)
        nil

      _ ->
        nil
    end
  end

  @doc false
  @spec guest_port() :: pos_integer()
  def guest_port, do: port() - 2 * runs()

  # The ports of `ports` a run may take. A guest whose holder ended counts as
  # a run, so the last free seat is not one while it runs (`testing/FR-935`).
  defp open(ports), do: if(ports == seats() and alone?(), do: [], else: ports)

  defp alone? do
    match?(%{"guest" => true}, Records.read(guest_port())) and not free?(guest_port()) and
      Enum.count(seats(), &free?/1) == 1
  end

  @doc false
  @spec seats() :: [pos_integer()]
  def seats, do: for(index <- 0..(runs() - 1), do: port() - 2 * index)

  @doc "The number of heavy seats of this product on this machine."
  @spec count() :: pos_integer()
  def count, do: runs()

  defp runs do
    case Gatehouse.Config.override(:heavy_runs) do
      count when is_integer(count) and count > 0 -> count
      _ -> env_runs()
    end
  end

  defp env_runs, do: named_runs() || 1

  @doc "The seat count `GATEHOUSE_HEAVY_RUNS` names, or nil when it names none (`testing/FR-1526`)."
  @spec named_runs() :: pos_integer() | nil
  def named_runs do
    case Integer.parse(Gatehouse.Config.env(@runs_env) || "") do
      {count, ""} when count > 0 -> count
      _ -> nil
    end
  end

  @doc "How many of this product's seats are held (`testing/FR-1526`)."
  @spec seats_held() :: non_neg_integer()
  def seats_held, do: Enum.count(seats(), &(not free?(&1)))

  @doc false
  @spec port() :: pos_integer()
  def port do
    case Gatehouse.Config.override(:heavy_port) || Gatehouse.Config.env(@port_env) do
      nil -> @port
      port -> String.to_integer(to_string(port))
    end
  end
end
