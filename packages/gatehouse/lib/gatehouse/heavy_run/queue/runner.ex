defmodule Gatehouse.HeavyRun.Queue.Runner do
  @moduledoc """
  The process behind a queued heavy run (`testing/FR-1239`, `testing/FR-1240`):
  `launch/2` starts it apart from the caller, a user unit in `heavy.slice`
  where systemd runs one and a detached process elsewhere (design D3), and
  `execute/2` runs the admitted command, under `mise exec --` where `mise` is
  on the PATH, with its timeout counted from then, stopping it with TERM and,
  10 seconds on, KILL.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Queue.Tickets

  @kill_grace_ms 10_000
  @timeout_exit 124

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
  """
  @spec execute(map(), String.t()) :: {integer(), map()}
  def execute(ticket, token) do
    [_ | args] = ticket["command"]
    {path, args} = toolchain(ticket["path"], args)

    port =
      Port.open({:spawn_executable, path}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: args,
        cd: ticket["cwd"],
        env: [{~c"GATEHOUSE_HEAVY_RUN", to_charlist(token)}]
      ])

    deadline = ticket["timeout_ms"] && now_ms() + ticket["timeout_ms"]
    collect(port, deadline)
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

  defp collect(port, deadline) do
    receive do
      {^port, {:data, data}} ->
        IO.binwrite(data)
        collect(port, deadline)

      {^port, {:exit_status, status}} ->
        {status, %{}}
    after
      remaining(deadline) ->
        # A run that exited as its timeout passed has closed its port:
        # `Port.info/2` answers nil, and its exit status waits in the mailbox.
        case Port.info(port, :os_pid) do
          {:os_pid, pid} ->
            IO.puts("heavy run: the run's timeout passed; stopping it")
            System.cmd("kill", ["-TERM", Integer.to_string(pid)], stderr_to_stdout: true)
            stopped(port, pid)

          nil ->
            collect(port, nil)
        end
    end
  end

  defp remaining(nil), do: :infinity
  defp remaining(deadline), do: max(deadline - now_ms(), 0)

  defp stopped(port, pid) do
    receive do
      {^port, {:data, data}} ->
        IO.binwrite(data)
        stopped(port, pid)

      {^port, {:exit_status, _status}} ->
        {@timeout_exit, %{"timed_out" => true}}
    after
      @kill_grace_ms ->
        System.cmd("kill", ["-KILL", Integer.to_string(pid)], stderr_to_stdout: true)
        stopped(port, pid)
    end
  end

  defp now_ms, do: System.monotonic_time(:millisecond)
end
