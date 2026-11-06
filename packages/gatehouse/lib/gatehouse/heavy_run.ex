defmodule Gatehouse.HeavyRun do
  @moduledoc """
  One heavy run at a time on this machine (`testing/FR-935`): a full suite, a
  push gate, a Molecule scenario or an image build. The lock is a listening
  loopback port, so the kernel frees it when its holder dies, and no sleeper
  can keep it past the work. A record beside the port says who holds it, for a waiter
  to print; the port alone decides.

  `hold/2` is a whole run, waiting for the port: its OS children are inside it
  and do not wait on it; with `root:` it records its wait for the port as a
  `wait` event `on: heavy_run` (`coding-loop/FR-169`). `mix gatehouse.heavy` is its door. `turn/2` is one scenario or image build: inside a run it takes turns with
  the run's other scenarios on a second port, and alone it takes the machine's
  port. `GATEHOUSE_HEAVY_PORT` moves both ports, for a test.

  Holding the machine's port, a run first reads the Docker VM's free disk
  and refuses below the floor (`Gatehouse.HeavyRun.DockerDisk`,
  `testing/FR-945`), so the number is the one the run will have.
  """

  alias Gatehouse.HeavyRun.DockerDisk

  @port 47_047
  @port_env "GATEHOUSE_HEAVY_PORT"
  @inside_env "GATEHOUSE_HEAVY_RUN"
  @retry_ms 1_000
  @note_every_ms 60_000

  @doc false
  @spec hold(String.t(), (-> result), keyword()) :: result when result: term()
  def hold(label, fun, opts \\ []) do
    if inside?() do
      fun.()
    else
      locked(port(), label, opts, fn token ->
        DockerDisk.check!()
        System.put_env(@inside_env, token)

        try do
          fun.()
        after
          System.delete_env(@inside_env)
        end
      end)
    end
  end

  @doc "Runs `fun` once no other scenario of this run, or else no other heavy run, is inside."
  @spec turn(String.t(), (-> result)) :: result when result: term()
  def turn(label, fun) do
    if inside?() do
      locked(port() + 1, label, [], fn _token -> fun.() end)
    else
      locked(port(), label, [], fn _token ->
        DockerDisk.check!()
        fun.()
      end)
    end
  end

  # `clock:` and `sleep:` are the seams a test moves time through.
  defp locked(port, label, opts, fun) do
    clock = Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end)
    started = clock.()
    socket = take(port, label, nil, Keyword.get(opts, :sleep, &Process.sleep/1))
    waited(opts[:root], label, clock.() - started)
    token = write_record(port, label)

    try do
      fun.(token)
    after
      File.rm(record_path(port))
      :gen_tcp.close(socket)
    end
  end

  defp take(port, label, noted, sleep) do
    case listen(port) do
      {:ok, socket} ->
        socket

      {:error, :eaddrinuse} ->
        noted = note(port, label, noted)
        sleep.(@retry_ms)
        take(port, label, noted, sleep)

      {:error, reason} ->
        raise "cannot take the heavy run lock on port #{port}: #{:inet.format_error(reason)}"
    end
  end

  defp waited(nil, _label, _ms), do: :ok

  defp waited(root, label, ms) do
    data = %{"on" => "heavy_run", "ms" => ms, "holder" => Gatehouse.Events.key(label)}

    case Gatehouse.Events.append(root, "wait", data, source: "heavy_run") do
      :ok -> :ok
      {:error, line} -> IO.puts(:stderr, "heavy run: #{line}")
    end
  end

  defp listen(port), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false, backlog: 1)

  defp note(port, label, noted) do
    now = System.monotonic_time(:millisecond)
    holder = holder(port)

    case noted do
      {^holder, at} when now - at < @note_every_ms ->
        noted

      _ ->
        IO.puts(:stderr, "heavy run: #{label} is waiting for #{holder}")
        {holder, now}
    end
  end

  defp holder(port) do
    with %{"label" => label, "pid" => pid, "dir" => dir, "since" => since} <- read_record(port),
         true <- alive?(pid) do
      "#{label} (pid #{pid}, in #{dir}, since #{since})"
    else
      _ -> "a process with no record; find it with: lsof -nP -iTCP:#{port} -sTCP:LISTEN"
    end
  end

  defp alive?(pid), do: match?({_, 0}, System.cmd("ps", ["-p", pid], stderr_to_stdout: true))

  defp inside? do
    with token when is_binary(token) <- System.get_env(@inside_env),
         %{"token" => ^token} <- read_record(port()),
         {:error, :eaddrinuse} <- listen(port()) do
      true
    else
      {:ok, socket} ->
        :gen_tcp.close(socket)
        false

      _ ->
        false
    end
  end

  defp port do
    case System.get_env(@port_env) do
      nil -> @port
      port -> String.to_integer(port)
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
    File.rename!(temporary, path)
    token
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
    state = System.get_env("XDG_STATE_HOME") || Path.join(System.user_home!(), ".local/state")
    Path.join(state, "gatehouse/heavy-#{port}")
  end
end
