defmodule LagrangeTestKit.NativeServer do
  @moduledoc """
  The test server of a machine whose Docker does not answer (`testing/FR-12209`): the
  installed PostgreSQL of the pinned image's major version, on a free port of 127.0.0.1.
  Each server has a directory of its own under the account's temporary directory, and its
  idle watch removes that directory once it stopped the server.
  """
  @moduledoc tier: :internal

  @type server :: %{dir: Path.t(), port: :inet.port_number()}

  @doc "The directory of the installed binaries of `image`'s major version, or `nil`."
  @spec bin(String.t(), [Path.t()] | nil) :: Path.t() | nil
  def bin(image, dirs \\ nil) do
    with [_, major] <- Regex.run(~r/(?:pg|postgres:)(\d+)/, image) do
      Enum.find(dirs || dirs(major), &(major(&1) == major))
    end
  end

  defp dirs(major) do
    on_path = if initdb = System.find_executable("initdb"), do: [Path.dirname(initdb)], else: []

    on_path ++
      [
        "/opt/homebrew/opt/postgresql@#{major}/bin",
        "/usr/local/opt/postgresql@#{major}/bin",
        "/usr/lib/postgresql/#{major}/bin"
      ]
  end

  defp major(dir) do
    with true <- Enum.all?(~w(initdb pg_ctl postgres), &File.exists?(Path.join(dir, &1))),
         {out, 0} <- System.cmd(Path.join(dir, "postgres"), ["--version"], stderr_to_stdout: true),
         [_, major] <- Regex.run(~r/ (\d+)/, out) do
      major
    else
      _ -> nil
    end
  end

  @doc "The directory that holds the account's servers and the name of the shared one."
  @spec root() :: Path.t()
  def root, do: Path.join(System.tmp_dir!(), "lagrange-test-pg-#{System.get_env("USER")}")

  @doc "The shared server under `root`, when its process runs and takes connections."
  @spec shared(Path.t()) :: {:ok, server()} | :error
  def shared(root \\ root()) do
    with {:ok, dir} <- File.read(Path.join(root, "shared")), do: running(dir), else: (_ -> :error)
  end

  @doc "Starts the shared server under `root`, or returns the one another run just started."
  @spec start_shared(Path.t(), [String.t()], keyword()) :: server()
  def start_shared(bin, settings, opts \\ []) do
    root = opts[:root] || root()
    File.mkdir_p!(root)

    locked(Path.join(root, "lock"), fn ->
      with :error <- shared(root) do
        server = start(bin, settings, opts)
        next = Path.join(root, "shared.next")
        File.write!(next, server.dir)
        File.rename!(next, Path.join(root, "shared"))
        server
      else
        {:ok, server} -> server
      end
    end)
  end

  @doc """
  Starts a server in a new directory. `idle:` is the minutes without a client after which it
  stops, never at 0; `step:` is the seconds of such a minute.
  """
  @spec start(Path.t(), [String.t()], keyword()) :: server()
  def start(bin, settings, opts \\ []) do
    id = Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
    dir = Path.join(opts[:root] || root(), "#{System.pid()}-#{id}")
    File.mkdir_p!(dir)
    File.chmod!(dir, 0o700)
    password = Path.join(dir, "password")
    File.write!(password, "postgres")

    run!(bin, "initdb", [
      "--pgdata=#{data(dir)}",
      "--username=postgres",
      "--pwfile=#{password}",
      "--auth=scram-sha-256",
      "--encoding=UTF8",
      "--locale=en_US.UTF-8",
      "--no-sync"
    ])

    settings =
      ["listen_addresses=127.0.0.1", "unix_socket_directories=", "timezone=UTC"] ++
        ["log_timezone=UTC" | settings]

    options = Enum.map_join(settings, " ", &"-c #{&1}") <> " -p #{free_port()}"
    log = Path.join(dir, "log")
    run!(bin, "pg_ctl", ["-D", data(dir), "-l", log, "-w", "-o", options, "start"])

    {:ok, server} = running(dir)
    watch(bin, dir, Keyword.get(opts, :idle, 30), opts[:step] || 60)
    server
  end

  @doc "Stops a server and removes its directory."
  @spec stop(Path.t(), server()) :: :ok
  def stop(bin, %{dir: dir}) do
    run(bin, "pg_ctl", ["-D", data(dir), "-m", "immediate", "-w", "stop"])
    File.rm_rf!(dir)
    :ok
  end

  defp data(dir), do: Path.join(dir, "data")

  defp running(dir) do
    with {:ok, text} <- File.read(Path.join(data(dir), "postmaster.pid")),
         [pid, _data, _started, port, _socket, _listen, _shm, "ready" <> _ | _] <-
           String.split(text, "\n"),
         true <- LagrangeTestKit.Database.os_pid_alive?(String.to_integer(pid)) do
      {:ok, %{dir: dir, port: String.to_integer(port)}}
    else
      _ -> :error
    end
  end

  # Client backends are counted from the process titles, as in the container.
  defp watch(_bin, _dir, 0, _step), do: :ok

  defp watch(bin, dir, idle, step) do
    script = """
    (pid=$(head -n 1 "$1/data/postmaster.pid"); idle=0
    while sleep #{step} && kill -0 "$pid"; do
      n=$(ps -axo ppid=,command= | grep -cE "^ *$pid postgres: .*\\([0-9]+\\)")
      if [ "$n" = 0 ]; then idle=$((idle + 1)); else idle=0; fi
      if [ "$idle" -ge #{idle} ]; then "$2/pg_ctl" -D "$1/data" -m immediate -w stop; break; fi
    done
    rm -rf "$1") </dev/null >/dev/null 2>&1 &
    """

    {_, 0} = System.cmd("sh", ["-c", script, "lagrange-test-pg", dir, bin])
    :ok
  end

  defp run!(bin, command, args) do
    case run(bin, command, args) do
      {_, 0} -> :ok
      {out, status} -> Mix.raise("the test server: `#{command}` failed (#{status}):\n\n#{out}")
    end
  end

  # macOS PostgreSQL refuses to start without a locale in LC_ALL.
  defp run(bin, command, args) do
    System.cmd(Path.join(bin, command), args,
      env: [{"LC_ALL", "en_US.UTF-8"}],
      stderr_to_stdout: true
    )
  end

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)
    port
  end

  defp locked(lock, fun) do
    case File.ln_s(System.pid(), lock) do
      :ok ->
        try do
          fun.()
        after
          File.rm(lock)
        end

      {:error, :eexist} ->
        with {:ok, pid} <- File.read_link(lock),
             false <- LagrangeTestKit.Database.os_pid_alive?(String.to_integer(pid)),
             do: File.rm(lock)

        Process.sleep(100)
        locked(lock, fun)
    end
  end
end
