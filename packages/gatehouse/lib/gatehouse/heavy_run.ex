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

  alias Gatehouse.{FailFast, Seat}
  alias Gatehouse.HeavyRun.{Board, Bound, DockerDisk, Records, Turns}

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

      phase(label, "asks for a heavy seat")

      locked(seats(), label, Keyword.put(opts, :order, true), fn token ->
        phase(label, "has the heavy lock")

        host_seat(label, opts, fn ->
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
  first host seat when only the host seats are all held.
  """
  @spec admit(String.t()) :: {:ok, String.t(), (-> :ok)} | {:busy, pos_integer()}
  def admit(label) do
    with {:ok, seat} <- admit_seat(), do: admit_on(seat, label, %{})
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

  # Taken after the product's seat, so no run holds a host seat while it waits
  # for its own product; its wait is recorded by the product seat's alone.
  defp phase(label, text) do
    if System.get_env("GATEHOUSE_PHASE_LOG") == "1",
      do: IO.puts(:stderr, "heavy run: #{label} #{text}")
  end

  defp host_seat(label, opts, fun) do
    case Records.host_seats() do
      [] -> fun.()
      ports -> locked(ports, label, Keyword.delete(opts, :root), fn _token -> fun.() end)
    end
  end

  @doc """
  Runs `fun` holding one of the machine's test lane slots, waiting while
  every one is held (`testing/FR-901`). The slots are the loopback ports
  after the heavy-run ports, one per `System.schedulers_online/0` unless
  `GATEHOUSE_MACHINE_SLOTS` pins the count. `fun` gets the env its lane's
  process takes, which marks the seat: a lane run inside a lane, as a test
  of the runner does, takes no second slot and cannot wait on its parent.
  So the test lanes of every runner on the machine never outnumber its CPUs,
  and the kernel frees a dead lane's seat.
  """
  @spec slot(String.t(), ([{String.t(), String.t()}] -> result)) :: result when result: term()
  def slot(label, fun) do
    if seat = System.get_env(@seat_env) do
      fun.([{@seat_env, seat}])
    else
      first = port() + 2
      {socket, port} = take_slot(Enum.to_list(first..(first + machine_slots() - 1)), label, false)

      try do
        fun.([{@seat_env, Integer.to_string(port)}])
      after
        :gen_tcp.close(socket)
      end
    end
  end

  defp turn_ports(seat) do
    extra = Turns.count() - 1
    first = port() + 2 + machine_slots() + div(port() - seat, 2) * extra
    [seat + 1 | Enum.to_list(first..(first + extra - 1)//1)]
  end

  @doc "The machine's slots: `GATEHOUSE_MACHINE_SLOTS`, else its schedulers (`testing/FR-901`)."
  def machine_slots do
    case Integer.parse(System.get_env(@slots_env, "")) do
      {count, ""} when count > 0 -> count
      _ -> System.schedulers_online()
    end
  end

  defp take_slot(ports, label, noted?) do
    case Enum.find_value(ports, &free_slot/1) do
      nil ->
        if not noted?,
          do: wait_note("machine slots: #{label} waits, all #{length(ports)} are held")

        Process.sleep(@slot_retry_ms)
        take_slot(ports, label, true)

      taken ->
        taken
    end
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

        try do
          fun.(token)
        after
          File.rm(Records.path(port))
          :gen_tcp.close(socket)
        end
    end
  end

  # The ticket is given up once the run has its seat or stops waiting.
  defp taking(ports, label, wait) do
    take(ports, label, nil, wait)
  after
    leave(wait.ticket)
  end

  defp join(label) do
    opts = seat_opts()
    request = Seat.request(label, :heavy, Keyword.put(opts, :label, label))

    case Seat.Records.join(request, scope(), opts) do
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

  defp first?({request, opts}), do: Seat.Records.first?(request, opts)
  defp first?(_unordered), do: true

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

  @doc false
  @spec inside() :: {pos_integer(), String.t()} | nil
  def inside, do: Enum.find_value(seats() ++ [guest_port()], &inside_at/1)

  defp inside_at(seat) do
    with token when is_binary(token) <- System.get_env(@inside_env),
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
