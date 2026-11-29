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

  alias Gatehouse.{Budget, Config}
  alias Gatehouse.HeavyRun.{Arrival, Bound, DockerDisk, Records, Turns}

  @port 47_047
  @port_env "GATEHOUSE_HEAVY_PORT"
  @inside_env "GATEHOUSE_HEAVY_RUN"
  @runs_env "GATEHOUSE_HEAVY_RUNS"
  @slots_env "GATEHOUSE_MACHINE_SLOTS"
  @wait_env "GATEHOUSE_HEAVY_WAIT_MS"
  @seat_env "GATEHOUSE_MACHINE_SLOT"
  @slot_retry_ms 200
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
    if inside() do
      fun.()
    else
      opts = Keyword.put_new_lazy(opts, :limit, &wait_limit/0)

      locked(seats(), label, Keyword.merge(opts, order: true, held: true), fn token ->
        host_seat(label, Keyword.put(opts, :held, true), fn ->
          DockerDisk.check!()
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
  turn first refuses below the Docker VM's free-disk floor.
  """
  @spec turn(String.t(), (-> result)) :: result when result: term()
  def turn(label, fun) do
    if seat = inside() do
      locked(turn_ports(seat), label, [], fn _token ->
        DockerDisk.check!()
        fun.()
      end)
    else
      locked(seats(), label, [], fn _token ->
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
         {:ok, {socket, port}} <- admit_seat(),
         {:ok, host} <- admit_host(socket) do
      token = Records.write(port, label)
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
    case Arrival.before(since) do
      nil -> :ok
      label -> {:behind, label}
    end
  end

  defp admit_seat do
    case Enum.find_value(seats(), &seize/1) do
      nil -> {:busy, hd(seats())}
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
        ticket = if index == 0, do: Arrival.join(seat.label)

        wait = %{
          clock: clock,
          started: clock.(),
          limit: nil,
          sleep: &Process.sleep/1,
          ticket: ticket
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
      (Arrival.waiting?() or not Enum.any?(seats(), &free?/1) or host_full?())
  end

  @doc """
  Whether `admit/1` would find a seat and a host seat now
  (`testing/FR-1408`). It looks at each seat and takes none.
  """
  @spec seat_free?() :: boolean()
  def seat_free?, do: Enum.any?(seats(), &free?/1) and not host_full?()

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

  # Taken after the product's seat, so no run holds a host seat while it waits
  # for its own product; its wait is recorded by the product seat's alone.
  defp host_seat(label, opts, fun) do
    case Records.host_seats() do
      [] -> fun.()
      ports -> locked(ports, label, Keyword.delete(opts, :root), fn _token -> fun.() end)
    end
  end

  @doc """
  Runs `fun` holding one of the machine's test lane slots, waiting while
  every one is held (`testing/FR-901`). The slots are the first
  `machine_slots/0` loopback ports of a span after the heavy-run ports.
  Unless the count is pinned, a slot waits while free memory is under the
  reserve and another slot is held. `fun` gets the env its lane's
  process takes, which marks the seat: a lane run inside a lane, as a test
  of the runner does, takes no second slot and cannot wait on its parent.
  So the test lanes of every runner on the machine never outnumber its CPUs
  or its free memory, and the kernel frees a dead lane's seat.
  """
  @spec slot(String.t(), ([{String.t(), String.t()}] -> result)) :: result when result: term()
  def slot(label, fun) do
    if seat = env(:machine_slot_env, @seat_env) do
      fun.([{@seat_env, seat}])
    else
      {socket, port} = take_slot(slot_ports(), label, nil)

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
      nil -> System.get_env(name)
      :unset -> nil
      value -> value
    end
  end

  defp machine_inputs, do: (Config.override(:machine_inputs) || (&default_inputs/0)).()

  defp default_inputs do
    %{
      cpus: System.schedulers_online(),
      available: Budget.available(),
      reserve: Budget.reserve(%{total: Budget.total()}),
      cost: Budget.cost("lane")
    }
  end

  defp gb(bytes), do: "#{Float.round(bytes / (1024 * 1024 * 1024), 1)} GB"

  defp take_slot(ports, label, noted) do
    case Enum.find_value(ports, &free_slot/1) do
      nil ->
        noted = slot_note(noted, :held, "all #{length(ports)} are held", label)
        Process.sleep(@slot_retry_ms)
        take_slot(ports, label, noted)

      {socket, port} = taken ->
        case short(ports, port) do
          nil ->
            taken

          why ->
            :gen_tcp.close(socket)
            noted = slot_note(noted, :memory, why, label)
            Process.sleep(@slot_retry_ms)
            take_slot(ports, label, noted)
        end
    end
  end

  # Why a slot taker under the reserve waits, nil when it may start: a
  # pinned count, free memory at or above the reserve, or no other slot held.
  defp short(ports, taken) do
    %{available: available, reserve: reserve} =
      if pinned_slots(), do: %{available: nil, reserve: 0}, else: machine_inputs()

    if is_integer(available) and available < reserve and
         Enum.any?(ports, &(&1 != taken and not free?(&1))),
       do: "free memory #{gb(available)} is under the #{gb(reserve)} reserve"
  end

  defp slot_note(reason, reason, _why, _label), do: reason

  defp slot_note(_noted, reason, why, label) do
    wait_note("machine slots: #{label} waits, #{why}")
    reason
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

  # `clock:` and `sleep:` are the seams a test moves time through.
  defp locked(ports, label, opts, fun) do
    clock = Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end)
    sleep = Keyword.get(opts, :sleep, &Process.sleep/1)
    ticket = if opts[:order], do: Arrival.join(label)
    wait = %{clock: clock, started: clock.(), limit: opts[:limit], sleep: sleep, ticket: ticket}

    case taking(ports, label, wait) do
      :ran_out ->
        ran_out(ports, label, opts, clock.() - wait.started)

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

  # The ticket is given up once the run has its seat or stops waiting.
  defp taking(ports, label, wait) do
    take(ports, label, nil, wait)
  after
    Arrival.leave(wait.ticket)
  end

  defp take(ports, label, noted, wait) do
    case if(Arrival.first?(wait.ticket), do: Enum.find_value(ports, &seize/1)) do
      nil ->
        if wait.limit && wait.clock.() - wait.started >= wait.limit do
          :ran_out
        else
          noted = note(ports, label, noted)
          wait.sleep.(@retry_ms)
          take(ports, label, noted, wait)
        end

      taken ->
        taken
    end
  end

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

  defp wait_limit do
    case Gatehouse.Config.override(:heavy_wait_ms) || System.get_env(@wait_env) do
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
  Prints `text`, a wait note of this run, on stderr (`testing/FR-1477`,
  design D2). Inside a holder it goes as a request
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

  defp inside, do: Enum.find(seats(), &inside?/1)

  defp inside?(seat) do
    with token when is_binary(token) <- System.get_env(@inside_env),
         %{"token" => ^token} <- Records.read(seat),
         {:error, :eaddrinuse} <- listen(seat) do
      true
    else
      {:ok, socket} ->
        :gen_tcp.close(socket)
        false

      _ ->
        false
    end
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

  defp env_runs do
    case Integer.parse(System.get_env(@runs_env, "")) do
      {count, ""} when count > 0 -> count
      _ -> 1
    end
  end

  @doc false
  @spec port() :: pos_integer()
  def port do
    case Gatehouse.Config.override(:heavy_port) || System.get_env(@port_env) do
      nil -> @port
      port -> String.to_integer(to_string(port))
    end
  end
end
