defmodule Gatehouse.HeavyRun.Queue.Runner do
  @moduledoc """
  The process behind a queued heavy run (`testing/FR-1239`, `testing/FR-1240`):
  `launch/2` starts it apart from the caller, a user unit in `heavy.slice`
  where systemd runs one and a detached process elsewhere, and
  `execute/3` runs the admitted command under its guard, and under
  `mise exec --` where `mise` is on the PATH, with its timeout counted from
  then. Every stop the queue makes goes one way (`testing/FR-1355`): TERM to
  the guard, which passes it to the command and every process it started and
  KILLs them 10 seconds on.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Child
  alias Gatehouse.HeavyRun.Queue.Tickets
  alias Gatehouse.HeavyRun.RawIO

  @timeout_exit 124
  @term_exit 143
  @cancel_exit 130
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

  # ⚠️ A user unit, so the run outlives the caller's session.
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
    ] ++ Child.setenv(ticket["env"])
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

  @doc "The names with a value in the enqueuer's environment, which its ticket records for the runner."
  @spec env_names() :: [String.t()]
  def env_names,
    do: for({name, value} <- System.get_env(), value != "", env_name?(name), do: name)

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
  `GATEHOUSE_HEAVY_ROUTE` (`deployment/FR-580`), and every queued run the file
  a command without room of its own writes to in `GATEHOUSE_HEAVY_NO_ROOM`.
  With `queue:` the command runs under the guard (`priv/heavy_guard.pl`),
  which records a signal's sender in `ID.signal`; a run that got one ends
  with 128 plus its number and the record (`testing/FR-1355`). The run
  reads its ticket each second and stops on a cancel request
  (`testing/FR-1354`), and stops a run that printed nothing and used no CPU
  for the ticket's `hang_ms` (`testing/FR-1356`, `Gatehouse.HeavyRun.Queue.Watch`).
  """
  @spec execute(map(), String.t(), keyword()) :: {integer(), map()}
  def execute(ticket, token, opts \\ []) do
    queue = opts[:queue]
    record = queue && Tickets.signal_path(queue, ticket["id"])
    [_ | args] = ticket["command"]
    {path, args} = toolchain(ticket["path"], args)

    child =
      Child.open(path, args,
        cd: ticket["cwd"],
        record: record,
        deadline_ms: ticket["timeout_ms"],
        hang_ms: ticket["hang_ms"],
        os_env:
          [{~c"GATEHOUSE_HEAVY_RUN", to_charlist(token)}] ++
            for(
              dir <- List.wrap(queue),
              do:
                {~c"GATEHOUSE_HEAVY_NO_ROOM",
                 to_charlist(Tickets.no_room_path(dir, ticket["id"]))}
            ) ++
            for(
              reason <- List.wrap(ticket["route_reason"]),
              do: {~c"GATEHOUSE_HEAVY_ROUTE", to_charlist(reason)}
            ),
        on_tick: fn -> requested(queue, ticket["id"]) end,
        on_stop: fn reason -> IO.puts("heavy run: #{stopping(reason)}; stopping it") end
      )

    {{notice?, _tail}, status, info} =
      Child.reduce(child, {false, ""}, fn data, acc ->
        RawIO.write(data)
        seen(acc, data)
      end)

    ended(info, status, notice?, record)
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

  # ⚠️ The BEAM's notice of a TERM may span two reads.
  defp seen({notice?, tail}, data) do
    text = tail <> data
    notice? = notice? or String.contains?(text, @notice)
    keep = min(byte_size(text), byte_size(@notice))
    {notice?, binary_part(text, byte_size(text) - keep, keep)}
  end

  defp stopping(:timeout), do: "the run's timeout passed"
  defp stopping({:stop, {:cancel, request}}), do: Gatehouse.HeavyRun.Queue.cancelled(request)
  defp stopping({:hang, quiet_ms}), do: "hung, quiet for #{div(quiet_ms, 1000)} s"

  # A cancel request a `cancel` wrote into the running ticket (`testing/FR-1354`).
  defp requested(queue, id) when is_binary(queue) do
    case Tickets.read(queue, id) do
      %{"cancel" => %{} = request} -> {:stop, {:cancel, request}}
      _ -> :ok
    end
  end

  defp requested(_queue, _id), do: :ok

  defp ended(%{ended_by: :timeout}, _status, _notice?, _record),
    do: {@timeout_exit, %{"timed_out" => true, "ended_by" => "timeout"}}

  defp ended(%{ended_by: {:stop, {:cancel, _}}}, _status, _notice?, _record),
    do: {@cancel_exit, %{"ended_by" => "cancel"}}

  defp ended(%{ended_by: {:hang, quiet_ms}}, _status, _notice?, _record),
    do: {@timeout_exit, %{"hung" => true, "ended_by" => "hang", "quiet_ms" => quiet_ms}}

  defp ended(_info, status, notice?, record) do
    case {signalled(record), status} do
      {%{} = sender, status} ->
        {status, %{"ended_by" => "signal", "signal" => sender}}

      {nil, 0} when notice? ->
        {@term_exit, %{"ended_by" => "signal", "signal" => %{"name" => "SIGTERM"}}}

      {nil, status} ->
        {status, %{}}
    end
  end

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
end
