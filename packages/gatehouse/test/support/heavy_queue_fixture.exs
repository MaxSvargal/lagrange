defmodule Gatehouse.HeavyQueueFixture do
  @moduledoc false
  # A heavy-run queue on its own ports and state directory. A run's command
  # writes its pid to `pid-NAME`, prints `NAME-out`, connects to the test's
  # loopback listener and sends its name, so the test receives the start as
  # a message in the order the runs started. A holding command then ends
  # with its exit code once the test answers on that socket, or when the
  # test's process exits and the socket closes.

  import ExUnit.Assertions
  import ExUnit.Callbacks

  def queue(dir, runs \\ 1) do
    # The queue lock is 31 below the first seat; one block holds every port.
    port = Gatehouse.Ports.heavy_port()
    {_, 0} = System.cmd("git", ~w(init -b main -q), cd: dir)
    File.write!(Path.join(dir, ".git/info/exclude"), "*\n")
    File.write!(Path.join(dir, ".gatehouse.exs"), "[heavy_run: [docker_free_floor: 0]]\n")

    # No host bound: unset, so a runner in a systemd user unit drops the
    # bound a host's converge puts in the user manager's environment.
    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_GATE_SLOT", nil},
      {"GATEHOUSE_SEAT_HELD", nil},
      {"GATEHOUSE_HEAVY_RUNS", Integer.to_string(runs)},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
      # A load the test sets, so a busy machine admits as an idle one (`testing/FR-1348`).
      {"GATEHOUSE_LOADAVG", Path.join(dir, "loadavg")},
      {"GATEHOUSE_LOAD_PER_CPU", nil},
      {"GATEHOUSE_SEAT_CPUS", nil},
      {"GATEHOUSE_LOCAL_ONLY", nil},
      # Not the enclosing lane-gate run's, whose reap would stop a runner unit that names its seat.
      {"LANE_GATE_EXIT", nil}
    ]

    File.write!(Path.join(dir, "loadavg"), "0.5 0.5 0.5\n")

    context = %{
      dir: dir,
      env: env,
      queue: Path.join(dir, "gatehouse/queue-#{port}"),
      signal: listen()
    }

    on_exit(fn -> kill_runners(context) end)
    context
  end

  @doc """
  The queue's runners start as user units of a user manager whose own
  environment adds `manager_env`, as `environment.d` does on a host: a
  `systemd-run` first on the enqueuer's PATH starts each runner detached,
  its log where the unit's would go, with the caller's environment and each
  name of `manager_env` the caller does not set, as `--setenv` names win.
  """
  def user_manager(context, manager_env) do
    bin = Path.join(context.dir, "manager-bin")
    File.mkdir_p!(bin)

    exports =
      Enum.map_join(manager_env, "", fn {name, value} ->
        ": \"${#{name}=#{value}}\"; export #{name}\n"
      end)

    File.write!(Path.join(bin, "systemd-run"), """
    #!/bin/sh
    while [ "$1" != "--" ]; do
      case "$1" in
        --property=StandardOutput=append:*) log="${1#*append:}" ;;
        --setenv) eval "$2=\\$$2"; export "$2" ;;
      esac
      shift
    done
    shift
    #{exports}nohup "$@" >>"$log" 2>&1 </dev/null &
    """)

    File.chmod!(Path.join(bin, "systemd-run"), 0o755)
    path = {"PATH", bin <> ":" <> System.get_env("PATH", "")}
    %{context | env: [path | context.env]}
  end

  # The listener stays with the test's process; an acceptor hands each
  # command's socket to it, so `{:tcp, socket, "NAME\n"}` arrives there.
  defp listen do
    {:ok, listener} =
      :gen_tcp.listen(0, [:binary, ip: {127, 0, 0, 1}, active: false, packet: :line])

    {:ok, port} = :inet.port(listener)
    test = self()
    spawn_link(fn -> accept(listener, test) end)
    port
  end

  defp accept(listener, test) do
    case :gen_tcp.accept(listener) do
      {:ok, socket} ->
        :ok = :gen_tcp.controlling_process(socket, test)
        :ok = :inet.setopts(socket, active: true)
        accept(listener, test)

      {:error, _} ->
        :ok
    end
  end

  # Every runner of the queue, by the ticket path in its arguments, so a
  # runner still starting, before it wrote its pid into its ticket, dies too.
  def kill_runners(context),
    do: System.cmd("pkill", ["-9", "-f", context.queue], stderr_to_stdout: true)

  def kill(pid), do: System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true)

  def script(context, name, opts \\ []) do
    code = Keyword.get(opts, :exit, 0)
    sleep = Keyword.get(opts, :sleep)

    wait =
      cond do
        sleep -> "sleep #{sleep}"
        Keyword.get(opts, :hold, true) -> "read -r _ <&3"
        true -> ":"
      end

    "echo $$ > pid-#{name}; echo #{name}-out; " <>
      "exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo #{name} >&3; #{wait}; exit #{code}"
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  def heavy(context, args, opts \\ []) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
    Mix.Tasks.Gatehouse.Heavy.run(#{inspect(args)})
    """

    System.cmd("elixir", code_path() ++ ["-e", script],
      cd: Keyword.get(opts, :cd, context.dir),
      env: context.env,
      stderr_to_stdout: true
    )
  end

  @doc "Enqueues `/bin/bash -c script` and returns its id."
  def enqueue_script(context, script, flags \\ []) do
    {output, 0} = heavy(context, ["enqueue"] ++ flags ++ ["--", "/bin/bash", "-c", script])
    output |> String.split("\n", trim: true) |> List.last() |> String.trim()
  end

  @doc "Whether OS process `pid` still runs."
  def alive?(pid) do
    case System.cmd("ps", ["-o", "stat=", "-p", to_string(pid)], stderr_to_stdout: true) do
      {stat, 0} -> not String.starts_with?(String.trim(stat), "Z")
      _ -> false
    end
  end

  def enqueue(context, name, opts \\ [], flags \\ []) do
    command = ["--", "/bin/bash", "-c", script(context, name, opts)]
    {output, 0} = heavy(context, ["enqueue"] ++ flags ++ command)
    output |> String.split("\n", trim: true) |> List.last() |> String.trim()
  end

  # A start waits on the runner's `elixir` boot, which a loaded host slows
  # without bound, so the window is the ceiling: 10 s under the 180 s timeout
  # of each module that imports this fixture.
  @start_window 170_000

  @doc "Asserts the next run to start is `name` and returns its socket."
  def assert_started(name, timeout \\ @start_window) do
    assert_receive {:tcp, socket, line}, timeout
    assert line == name <> "\n", "expected #{name} to start next, got #{String.trim(line)}"
    socket
  end

  @doc "Refutes that any run starts within `timeout` ms."
  def refute_started(timeout \\ 2_000), do: refute_receive({:tcp, _, _}, timeout)

  @doc "Lets a holding run end."
  def release(socket), do: :ok = :gen_tcp.send(socket, "go\n")

  def ticket(context, id),
    do: context.queue |> Path.join("#{id}.json") |> File.read!() |> JSON.decode!()

  def command_pid(context, name),
    do: context.dir |> Path.join("pid-#{name}") |> File.read!() |> String.trim()

  @doc "Sets the load the queue reads, one-minute and five-minute alike."
  def load(context, load),
    do: File.write!(Path.join(context.dir, "loadavg"), "#{load} #{load} 0\n")

  @doc "Writes the seat history rows `{kind, seconds, exit}`, oldest first."
  def history(context, rows) do
    File.mkdir_p!(Path.join(context.dir, "gatehouse"))

    project = Gatehouse.HeavyRun.Seat.project(context.dir)

    text =
      Enum.map_join(rows, fn
        {kind, seconds, exit} -> "#{kind}\t#{seconds}\t#{exit}\t\t0\t#{project}\n"
        {kind, seconds, exit, other} -> "#{kind}\t#{seconds}\t#{exit}\t\t0\t#{other}\n"
      end)

    File.write!(Path.join(context.dir, "gatehouse/seat-history.tsv"), text)
  end

  @doc """
  Writes a ticket of `state` and `kind` with a live runner whose arguments
  name it, admitted or enqueued `ago` seconds back; returns its id.
  """
  def put_ticket(context, state, kind, ago, extra \\ %{}) do
    at = System.os_time(:microsecond) - ago * 1_000_000
    id = "#{at}-#{Base.encode16(:crypto.strong_rand_bytes(2), case: :lower)}"
    port = Port.open({:spawn_executable, "/bin/sh"}, args: ["-c", "sleep 600; :", id])
    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> kill(pid) end)
    File.mkdir_p!(context.queue)

    command =
      if kind == "prepush",
        do: ["mix", "prepush"],
        else: ["mix", "gatehouse.step", String.trim_leading(kind, "step:")]

    ticket =
      Map.merge(
        %{
          "id" => id,
          "command" => command,
          "path" => "/bin/true",
          "cwd" => context.dir,
          "env" => [],
          "enqueued" => at,
          "admitted" => if(state == "running", do: at),
          "state" => state,
          "kind" => kind,
          "pid" => Integer.to_string(pid)
        },
        extra
      )

    File.write!(Path.join(context.queue, "#{id}.json"), JSON.encode!(ticket))
    id
  end

  @doc "The JSON report the last line of `seat --json` prints."
  def seat(context) do
    {out, 0} = heavy(context, ["seat", "--json"])
    out |> String.split("\n", trim: true) |> List.last() |> JSON.decode!()
  end
end
