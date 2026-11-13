defmodule Gatehouse.HeavyRun do
  @moduledoc """
  Heavy runs on this machine take turns (`testing/FR-935`): a full suite, a
  push gate, a Molecule scenario or an image build. A run holds one seat, a
  listening loopback port, so the kernel frees it when its holder dies, and no
  sleeper can keep it past the work. There is one seat unless
  `GATEHOUSE_HEAVY_RUNS` names more; the extra seats are the ports below the
  first, two apart. A record beside the port says who holds it, for a waiter
  to print; the port alone decides. A light run, such as a lane's
  `mix precommit`, takes no seat and waits on none.

  `hold/2` is a whole run, `turn/2` one scenario or image build and `slot/2` a
  test lane's seat (`testing/FR-901`); a run's turns take one of its turn
  slots, past the lane slots (`testing/FR-1094`). `GATEHOUSE_HEAVY_PORT` moves the first
  seat and the slots after it, for a test. Holding a seat, a run first refuses
  below the Docker VM's free-disk floor (`Gatehouse.HeavyRun.DockerDisk`,
  `testing/FR-945`).

  A host that sets `GATEHOUSE_HOST_HEAVY_RUNS` bounds the heavy runs of every
  product on it (`testing/FR-1231`): a run alone takes one of that many host
  seats after its product's seat, the ports from `GATEHOUSE_HOST_HEAVY_PORT`
  (47000) down, two apart, with their records in `/tmp` for every account to
  read.
  """

  alias Gatehouse.HeavyRun.{DockerDisk, Turns}

  @port 47_047
  @port_env "GATEHOUSE_HEAVY_PORT"
  @inside_env "GATEHOUSE_HEAVY_RUN"
  @runs_env "GATEHOUSE_HEAVY_RUNS"
  @slots_env "GATEHOUSE_MACHINE_SLOTS"
  @wait_env "GATEHOUSE_HEAVY_WAIT_MS"
  @seat_env "GATEHOUSE_MACHINE_SLOT"
  @host_port 47_000
  @host_port_env "GATEHOUSE_HOST_HEAVY_PORT"
  @host_runs_env "GATEHOUSE_HOST_HEAVY_RUNS"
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
    if inside() do
      fun.()
    else
      opts = Keyword.put_new_lazy(opts, :limit, &wait_limit/0)

      locked(seats(), label, opts, fn token ->
        host_seat(label, opts, fn ->
          DockerDisk.check!()
          System.put_env(@inside_env, token)

          try do
            fun.()
          after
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

  # Taken after the product's seat, so no run holds a host seat while it waits
  # for its own product; its wait is recorded by the product seat's alone.
  defp host_seat(label, opts, fun) do
    case host_seats() do
      [] -> fun.()
      ports -> locked(ports, label, Keyword.delete(opts, :root), fn _token -> fun.() end)
    end
  end

  defp host_seats do
    case Integer.parse(System.get_env(@host_runs_env, "")) do
      {count, ""} when count > 0 -> for index <- 0..(count - 1), do: host_port() - 2 * index
      _ -> []
    end
  end

  defp host_port do
    case Integer.parse(System.get_env(@host_port_env, "")) do
      {port, ""} when port > 0 -> port
      _ -> @host_port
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
      {socket, port} = take_slot(Enum.to_list(first..(first + slots() - 1)), label, false)

      try do
        fun.([{@seat_env, Integer.to_string(port)}])
      after
        :gen_tcp.close(socket)
      end
    end
  end

  defp turn_ports(seat) do
    extra = Turns.count() - 1
    first = port() + 2 + slots() + div(port() - seat, 2) * extra
    [seat + 1 | Enum.to_list(first..(first + extra - 1)//1)]
  end

  defp slots do
    case Integer.parse(System.get_env(@slots_env, "")) do
      {count, ""} when count > 0 -> count
      _ -> System.schedulers_online()
    end
  end

  defp take_slot(ports, label, noted?) do
    case Enum.find_value(ports, &free_slot/1) do
      nil ->
        if not noted?,
          do: IO.puts(:stderr, "machine slots: #{label} waits, all #{length(ports)} are held")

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
    wait = %{clock: clock, started: clock.(), limit: opts[:limit], sleep: sleep}

    case take(ports, label, nil, wait) do
      :ran_out ->
        ran_out(ports, label, opts, clock.() - wait.started)

      {socket, port} ->
        waited(opts[:root], label, clock.() - wait.started)
        token = write_record(port, label)

        try do
          fun.(token)
        after
          File.rm(record_path(port))
          :gen_tcp.close(socket)
        end
    end
  end

  defp take(ports, label, noted, wait) do
    case Enum.find_value(ports, &seize/1) do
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
        IO.puts(:stderr, "heavy run: #{label} is waiting for #{holder}")
        {holder, now}
    end
  end

  defp holders(ports), do: Enum.map_join(ports, "; ", &holder/1)

  defp holder(port) do
    with %{"label" => label, "pid" => pid, "dir" => dir, "since" => since} <- read_record(port),
         true <- alive?(pid) do
      "#{label} (pid #{pid}, in #{dir}, since #{since})"
    else
      _ -> "a process with no record; find it with: lsof -nP -iTCP:#{port} -sTCP:LISTEN"
    end
  end

  defp alive?(pid), do: match?({_, 0}, System.cmd("ps", ["-p", pid], stderr_to_stdout: true))

  defp inside, do: Enum.find(seats(), &inside?/1)

  defp inside?(seat) do
    with token when is_binary(token) <- System.get_env(@inside_env),
         %{"token" => ^token} <- read_record(seat),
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

  defp seats, do: for(index <- 0..(runs() - 1), do: port() - 2 * index)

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

  defp port do
    case Gatehouse.Config.override(:heavy_port) || System.get_env(@port_env) do
      nil -> @port
      port -> String.to_integer(to_string(port))
    end
  end

  defp write_record(port, label) do
    token = "#{System.pid()}-#{System.os_time()}"
    path = record_path(port)
    File.mkdir_p!(Path.dirname(path))

    record = %{
      token: token,
      label: label,
      pid: System.pid(),
      dir: File.cwd!(),
      since: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    }

    temporary = "#{path}.#{token}"
    File.write!(temporary, JSON.encode!(record))
    rename_record(temporary, path, port in host_seats())
    token
  end

  # A host seat's record left by another account's dead holder cannot be
  # replaced in `/tmp`; the seat is still this run's, and a waiter names the
  # port instead.
  defp rename_record(temporary, path, host?) do
    case File.rename(temporary, path) do
      :ok ->
        :ok

      {:error, _reason} when host? ->
        File.rm(temporary)

      {:error, reason} ->
        raise File.RenameError,
          reason: reason,
          action: "rename",
          source: temporary,
          destination: path
    end
  end

  defp read_record(port) do
    with {:ok, text} <- File.read(record_path(port)),
         {:ok, record} <- JSON.decode(text) do
      record
    else
      _ -> nil
    end
  end

  defp record_path(port) do
    if port in host_seats(), do: "/tmp/gatehouse-host-heavy-#{port}", else: state_record(port)
  end

  defp state_record(port) do
    state = System.get_env("XDG_STATE_HOME") || Path.join(System.user_home!(), ".local/state")
    Path.join(state, "gatehouse/heavy-#{port}")
  end
end
