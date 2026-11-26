defmodule Gatehouse.HeavyRun.Queue.Runner do
  @moduledoc """
  The process behind a queued heavy run (`testing/FR-1239`, `testing/FR-1240`):
  `launch/2` starts it apart from the caller, a user unit in `heavy.slice`
  where systemd runs one and a detached process elsewhere (design D3), and
  `execute/3` runs the admitted command under its guard, and under
  `mise exec --` where `mise` is on the PATH, with its timeout counted from
  then. Every stop the queue makes goes one way (`testing/FR-1355`): TERM to
  the guard, which passes it to the command and every process it started and
  KILLs them 10 seconds on.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Queue.{Tickets, Watch}

  @kill_grace_ms 10_000
  @guard_grace_ms 20_000
  @timeout_exit 124
  @term_exit 143
  @cancel_exit 130
  @tick_ms 1_000
  @notice "SIGTERM received - shutting down"

  @doc "Records `ticket` as launched now with no runner yet and starts its runner."
  @spec launch(Path.t(), map()) :: :ok
  def launch(queue, ticket) do
    ticket = Map.merge(ticket, %{"pid" => nil, "launched" => System.os_time(:second)})
    :ok = Tickets.write(queue, ticket)
    log = Tickets.log_path(queue, ticket["id"])
    script = "Gatehouse.HeavyRun.Queue.runner(hd(System.argv()))"
    argv = [elixir() | code_path()] ++ ["-e", script, Tickets.path(queue, ticket["id"])]
    if unit(ticket, argv, log) != :ok, do: detached(ticket, argv, log), else: :ok
  end

  # A user unit, so the run outlives the caller's session and sits in
  # `heavy.slice`.
  defp unit(ticket, argv, log) do
    with path when is_binary(path) <- System.find_executable("systemd-run"),
         {_, 0} <-
           System.cmd(path, unit_args(ticket, log) ++ ["--" | argv], stderr_to_stdout: true) do
      :ok
    else
      _ -> :error
    end
  end

  defp unit_args(ticket, log) do
    [
      "--user",
      "--quiet",
      "--collect",
      "--unit=gatehouse-heavy-#{ticket["id"]}",
      "--slice=heavy.slice",
      "--working-directory=#{ticket["cwd"]}",
      "--property=StandardOutput=append:#{log}",
      "--property=StandardError=append:#{log}"
    ] ++ for name <- ticket["env"], do: "--setenv=#{name}"
  end

  defp detached(ticket, argv, log) do
    {_, 0} =
      System.cmd("/bin/sh", ["-c", ~s(nohup "$@" >>"$0" 2>&1 </dev/null &), log | argv],
        cd: ticket["cwd"]
      )

    :ok
  end

  defp elixir do
    System.find_executable("elixir") || raise "heavy run: no elixir executable to run the queue"
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  @doc "The names of the enqueuer's environment, which its ticket records for the runner."
  @spec env_names() :: [String.t()]
  def env_names, do: for({name, _} <- System.get_env(), env_name?(name), do: name)

  @doc """
  Keeps in the runner's environment only the names `ticket` recorded. A user
  unit starts in the user manager's environment and `--setenv` only adds the
  enqueuer's names, so a variable the enqueuer unset, such as a host's
  `GATEHOUSE_HOST_HEAVY_RUNS` from `environment.d`, would come back and bound
  the run by host seats its enqueuer never asked for.
  """
  @spec adopt_env(map() | nil) :: :ok
  def adopt_env(%{"env" => names}) when is_list(names) do
    kept = MapSet.new(names)

    for {name, _} <- System.get_env(),
        env_name?(name),
        not MapSet.member?(kept, name),
        do: System.delete_env(name)

    :ok
  end

  def adopt_env(_ticket), do: :ok

  defp env_name?(name), do: name =~ ~r/\A[A-Za-z_][A-Za-z0-9_]*\z/

  @doc """
  Runs the admitted ticket's command inside the seat `token` names, its output
  to this process's, and returns its exit code with what the ticket gains.
  A run the router kept here or a seat refused gets the reason in
  `GATEHOUSE_HEAVY_ROUTE` (`deployment/FR-580`).
  With `queue:` the command runs under the guard (`priv/heavy_guard.pl`),
  which records a signal's sender in `ID.signal`; a run that got one ends
  with 128 plus its number and the record (`testing/FR-1355`). The run
  reads its ticket each second and stops on a cancel request
  (`testing/FR-1354`), and stops a run that printed nothing and used no CPU
  for the ticket's `hang_ms` (`testing/FR-1356`, `Gatehouse.HeavyRun.Queue.Watch`).
  """
  @spec execute(map(), String.t(), keyword()) :: {integer(), map()}
  def execute(ticket, token, opts \\ []) do
    record = opts[:queue] && Tickets.signal_path(opts[:queue], ticket["id"])
    {path, args, guarded?} = command(ticket, record)

    port =
      Port.open({:spawn_executable, path}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: args,
        cd: ticket["cwd"],
        env:
          [{~c"GATEHOUSE_HEAVY_RUN", to_charlist(token)}] ++
            for(
              reason <- List.wrap(ticket["route_reason"]),
              do: {~c"GATEHOUSE_HEAVY_ROUTE", to_charlist(reason)}
            )
      ])

    # A command that ended at once has closed its port: no pid to stop.
    pid = with {:os_pid, pid} <- Port.info(port, :os_pid), do: Integer.to_string(pid)

    %{
      port: port,
      pid: pid,
      guarded?: guarded?,
      record: record,
      deadline: ticket["timeout_ms"] && now_ms() + ticket["timeout_ms"],
      stop: nil,
      notice?: false,
      tail: "",
      queue: opts[:queue],
      id: ticket["id"],
      watch: Watch.new(ticket["hang_ms"], pid, now_ms())
    }
    |> tick()
    |> collect()
  end

  # The guard's command line holds the command's words, so a kill by pattern
  # reaches it too; without `perl` the command runs as itself. The toolchain wrap
  # goes inside the guard, so the guard stays the port's process.
  defp command(ticket, record) do
    [_ | args] = ticket["command"]
    {path, args} = toolchain(ticket["path"], args)
    perl = System.find_executable("perl")
    guard = guard()

    if record && perl && guard,
      do: {perl, [guard, record, path | args], true},
      else: {path, args, false}
  end

  # Under `mise exec --` where `mise` is on the PATH, so the run gets the
  # pins of the `mise.toml` of its directory whatever PATH the enqueuer had
  # (`testing/FR-1353`); the executable stays the one the enqueue resolved.
  defp toolchain(path, args) do
    case System.find_executable("mise") do
      nil -> {path, args}
      mise -> {mise, ["exec", "--", path | args]}
    end
  end

  defp guard do
    case :code.priv_dir(:gatehouse) do
      {:error, _} -> nil
      dir -> dir |> Path.join("heavy_guard.pl") |> then(&if(File.regular?(&1), do: &1))
    end
  end

  defp collect(%{port: port} = s) do
    receive do
      {^port, {:data, data}} ->
        IO.binwrite(data)
        collect(%{seen(s, data) | watch: Watch.output(s.watch)})

      {^port, {:exit_status, status}} ->
        ended(s, status)

      :tick ->
        s |> requested() |> watched() |> tick() |> collect()

      :kill ->
        if Port.info(port, :os_pid), do: signal("KILL", s.pid)
        collect(s)
    after
      remaining(s.deadline) -> collect(stop(s, :timeout))
    end
  end

  # The BEAM's notice of a TERM it got, perhaps across two reads.
  defp seen(s, data) do
    text = s.tail <> data
    notice? = s.notice? or String.contains?(text, @notice)
    keep = min(byte_size(text), byte_size(@notice))
    %{s | notice?: notice?, tail: binary_part(text, byte_size(text) - keep, keep)}
  end

  # The one stop: TERM to the guard, which passes it to the command's group
  # and KILLs that 10 s on; this KILLs the guard 20 s on.
  # Without the guard TERM and KILL go to the command alone, 10 s apart.
  defp stop(%{stop: nil} = s, reason) do
    IO.puts("heavy run: #{stopping(reason)}; stopping it")
    # A run that exited as the stop came has closed its port: `Port.info/2`
    # answers nil, and its exit status waits in the mailbox.
    if Port.info(s.port, :os_pid), do: signal("TERM", s.pid)
    Process.send_after(self(), :kill, if(s.guarded?, do: @guard_grace_ms, else: @kill_grace_ms))
    %{s | stop: reason, deadline: nil}
  end

  defp stop(s, _reason), do: %{s | deadline: nil}

  defp stopping(:timeout), do: "the run's timeout passed"
  defp stopping({:cancel, request}), do: Gatehouse.HeavyRun.Queue.cancelled(request)
  defp stopping({:hang, quiet_ms}), do: "hung, quiet for #{div(quiet_ms, 1000)} s"

  defp tick(s) do
    Process.send_after(self(), :tick, min(@tick_ms, Watch.span(s.watch)))
    s
  end

  # A cancel request a `cancel` wrote into the running ticket (`testing/FR-1354`).
  defp requested(%{stop: nil, queue: queue} = s) when is_binary(queue) do
    case Tickets.read(queue, s.id) do
      %{"cancel" => %{} = request} -> stop(s, {:cancel, request})
      _ -> s
    end
  end

  defp requested(s), do: s

  # The hang watch (`testing/FR-1356`): a run quiet for its `hang_ms` stops.
  defp watched(%{stop: nil, pid: pid} = s) when is_binary(pid) do
    case Watch.tick(s.watch, now_ms()) do
      {:ok, watch} -> %{s | watch: watch}
      {:hung, quiet_ms} -> stop(s, {:hang, quiet_ms})
    end
  end

  defp watched(s), do: s

  defp signal(name, pid), do: System.cmd("kill", ["-#{name}", pid], stderr_to_stdout: true)

  defp ended(%{stop: :timeout}, _status),
    do: {@timeout_exit, %{"timed_out" => true, "ended_by" => "timeout"}}

  defp ended(%{stop: {:cancel, _}}, _status), do: {@cancel_exit, %{"ended_by" => "cancel"}}

  defp ended(%{stop: {:hang, quiet_ms}}, _status),
    do: {@timeout_exit, %{"hung" => true, "ended_by" => "hang", "quiet_ms" => quiet_ms}}

  defp ended(s, status) do
    case {signalled(s.record), status} do
      {%{} = sender, status} ->
        {status, %{"ended_by" => "signal", "signal" => sender}}

      {nil, 0} when s.notice? ->
        {@term_exit, %{"ended_by" => "signal", "signal" => %{"name" => "SIGTERM"}}}

      {nil, status} ->
        {status, %{}}
    end
  end

  # The first signal the guard recorded: its name, and the sender's pid,
  # command line and directory where the system still showed them.
  defp signalled(nil), do: nil

  defp signalled(record) do
    with {:ok, text} <- File.read(record),
         [line | _] <- String.split(text, "\n", trim: true),
         [name, pid, args, cwd] <- String.split(line, "\t") do
      %{"name" => name, "pid" => known(pid), "args" => known(args), "cwd" => known(cwd)}
    else
      _ -> nil
    end
  end

  defp known("gone"), do: nil
  defp known(value), do: value

  defp remaining(nil), do: :infinity
  defp remaining(deadline), do: max(deadline - now_ms(), 0)

  defp now_ms, do: System.monotonic_time(:millisecond)
end
