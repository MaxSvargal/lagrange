defmodule Gatehouse.HeavyRun.Queue do
  @moduledoc """
  Heavy runs queued first come, first served (`testing/FR-1239`). A run is a
  ticket, `ID.json` in the queue directory beside the seat records, and a
  runner started at enqueue: it waits until its ticket is the oldest
  admissible one and a seat is free, takes the seat as `Gatehouse.HeavyRun`
  does, runs the command, and writes the exit code into the ticket. Every
  reader and writer of the tickets holds the queue lock, the loopback port 31
  below the first seat, so the kernel frees it with its holder. A ticket is
  `queued`, `running` or `ended`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.{DockerDisk, Records}

  @poll_ms 1_000
  @lock_retry_ms 20
  @lock_offset 31
  @keep_s 7 * 24 * 3600

  @doc "This machine's queue directory, one per first seat port."
  @spec dir() :: Path.t()
  def dir, do: Path.join(Records.state_dir(), "gatehouse/queue-#{HeavyRun.port()}")

  @doc """
  Records a run and starts its runner, returning its id at once. `after:` an
  id of a run that must end first; `root:` the checkout its wait event and
  disk floor are read in.
  """
  @spec enqueue([String.t()], keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def enqueue(command, opts \\ [])

  def enqueue([executable | _] = command, opts) do
    queue = dir()

    case System.find_executable(executable) do
      nil ->
        {:error, "no executable named #{executable}"}

      path ->
        locked(queue, fn ->
          if opts[:after] && !read(queue, opts[:after]),
            do: {:error, "no run with id #{opts[:after]}"},
            else: {:ok, record(queue, command, path, opts)}
        end)
    end
  end

  def enqueue([], _opts), do: {:error, "no command to run"}

  defp record(queue, command, path, opts) do
    now = System.os_time(:microsecond)
    id = "#{now}-#{Base.encode16(:crypto.strong_rand_bytes(2), case: :lower)}"

    ticket = %{
      "id" => id,
      "command" => command,
      "path" => path,
      "cwd" => File.cwd!(),
      "root" => opts[:root],
      "env" => env_names(),
      "after" => opts[:after],
      "enqueued" => now,
      "state" => "queued"
    }

    launch(queue, ticket)
    id
  end

  @doc false
  @spec runner(Path.t()) :: no_return()
  def runner(path) do
    queue = Path.dirname(path)
    id = Path.basename(path, ".json")
    System.put_env("GATEHOUSE_HEAVY_PORT", Integer.to_string(port_of(queue)))

    if locked(queue, fn -> claim(queue, id) end) == :ok,
      do: run_admitted(queue, wait_seat(queue, id))

    System.halt(0)
  end

  defp claim(queue, id) do
    case read(queue, id) do
      %{"state" => "queued", "pid" => pid} = ticket when pid in [nil, ""] ->
        write(queue, Map.put(ticket, "pid", System.pid()))

      %{"state" => "queued"} = ticket ->
        if alive?(ticket), do: :gone, else: write(queue, Map.put(ticket, "pid", System.pid()))

      _ ->
        :gone
    end
  end

  defp wait_seat(queue, id) do
    case locked(queue, fn -> admit(queue, id) end) do
      :wait ->
        Process.sleep(@poll_ms)
        wait_seat(queue, id)

      other ->
        other
    end
  end

  defp admit(queue, id) do
    tickets = tend(queue)
    mine = Enum.find(tickets, &(&1["id"] == id))

    cond do
      mine == nil or mine["state"] != "queued" or mine["pid"] != System.pid() ->
        :gone

      next(tickets)["id"] != id ->
        :wait

      true ->
        case HeavyRun.admit(label(mine)) do
          :busy ->
            :wait

          {:ok, token, release} ->
            ticket = Map.put(mine, "admitted", System.os_time(:microsecond))
            :ok = write(queue, Map.put(ticket, "state", "running"))
            {:ok, ticket, token, release}
        end
    end
  end

  defp run_admitted(_queue, :gone), do: :ok

  defp run_admitted(queue, {:ok, ticket, token, release}) do
    waited = div(ticket["admitted"] - ticket["enqueued"], 1000)
    if ticket["root"], do: HeavyRun.record_wait(ticket["root"], label(ticket), waited)

    {code, extra} =
      try do
        DockerDisk.check!(ticket["root"] || ticket["cwd"])
        execute(ticket, token)
      rescue
        error ->
          IO.puts("heavy run: #{Exception.message(error)}")
          {1, %{}}
      end

    ended = Map.merge(extra, %{"exit" => code, "ended" => System.os_time(:microsecond)})

    locked(queue, fn ->
      write(queue, queue |> read(ticket["id"]) |> Map.merge(ended) |> Map.put("state", "ended"))
    end)

    release.()
  end

  defp execute(ticket, token) do
    [_ | args] = ticket["command"]

    port =
      Port.open({:spawn_executable, ticket["path"]}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: args,
        cd: ticket["cwd"],
        env: [{~c"GATEHOUSE_HEAVY_RUN", to_charlist(token)}]
      ])

    collect(port)
  end

  defp collect(port) do
    receive do
      {^port, {:data, data}} ->
        IO.binwrite(data)
        collect(port)

      {^port, {:exit_status, status}} ->
        {status, %{}}
    end
  end

  # Under the queue lock: tickets ended a week ago go.
  defp tend(queue) do
    now = System.os_time(:second)
    for ticket <- tickets(queue), kept?(queue, ticket, now), do: ticket
  end

  defp kept?(queue, %{"state" => "ended", "ended" => ended} = ticket, now) do
    if now - div(ended, 1_000_000) > @keep_s do
      File.rm(ticket_path(queue, ticket["id"]))
      File.rm(log_path(queue, ticket["id"]))
      false
    else
      true
    end
  end

  defp kept?(_queue, _ticket, _now), do: true

  defp queued(tickets), do: Enum.filter(tickets, &(&1["state"] == "queued"))

  # The oldest queued ticket whose `after` run has ended or is gone.
  defp next(tickets) do
    states = Map.new(tickets, &{&1["id"], &1["state"]})

    tickets
    |> queued()
    |> Enum.find(&(states[&1["after"]] not in ["queued", "running"]))
  end

  defp launch(queue, ticket) do
    ticket = Map.merge(ticket, %{"pid" => nil, "launched" => System.os_time(:second)})
    :ok = write(queue, ticket)
    log = log_path(queue, ticket["id"])
    script = "Gatehouse.HeavyRun.Queue.runner(hd(System.argv()))"
    argv = [elixir() | code_path()] ++ ["-e", script, ticket_path(queue, ticket["id"])]
    if unit(ticket, argv, log) != :ok, do: detached(ticket, argv, log)
  end

  # A user unit where systemd runs one (design D3), so the run outlives the
  # caller's session and sits in `heavy.slice`.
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

  defp env_names do
    for {name, _} <- System.get_env(), name =~ ~r/\A[A-Za-z_][A-Za-z0-9_]*\z/, do: name
  end

  defp alive?(%{"pid" => pid, "id" => id}) when is_binary(pid) and pid != "" do
    case File.read("/proc/#{pid}/cmdline") do
      {:ok, args} ->
        String.contains?(args, id)

      {:error, _} ->
        case System.cmd("ps", ["-ww", "-o", "args=", "-p", pid], stderr_to_stdout: true) do
          {args, 0} -> String.contains?(args, id)
          _ -> false
        end
    end
  end

  defp alive?(_ticket), do: false

  defp label(ticket), do: Enum.join(ticket["command"], " ")

  defp tickets(queue) do
    queue
    |> Path.join("*.json")
    |> Path.wildcard()
    |> Enum.flat_map(&List.wrap(decode(&1)))
    |> Enum.sort_by(&{&1["enqueued"], &1["id"]})
  end

  defp read(queue, id), do: decode(ticket_path(queue, id))

  defp decode(path) do
    with {:ok, text} <- File.read(path),
         {:ok, ticket} <- JSON.decode(text) do
      ticket
    else
      _ -> nil
    end
  end

  defp write(queue, ticket) do
    path = ticket_path(queue, ticket["id"])
    temporary = "#{path}.#{System.pid()}"
    File.write!(temporary, JSON.encode!(ticket))
    File.rename!(temporary, path)
  end

  defp ticket_path(queue, id), do: Path.join(queue, "#{id}.json")
  defp log_path(queue, id), do: Path.join(queue, "#{id}.log")

  defp port_of(queue) do
    "queue-" <> port = Path.basename(queue)
    String.to_integer(port)
  end

  defp locked(queue, fun) do
    File.mkdir_p!(queue)
    socket = take_lock(port_of(queue) - @lock_offset)

    try do
      fun.()
    after
      :gen_tcp.close(socket)
    end
  end

  defp take_lock(port) do
    case :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false, backlog: 1) do
      {:ok, socket} ->
        socket

      {:error, :eaddrinuse} ->
        Process.sleep(@lock_retry_ms)
        take_lock(port)

      {:error, reason} ->
        raise "cannot take the heavy run queue lock on port #{port}: #{:inet.format_error(reason)}"
    end
  end
end
