defmodule Gatehouse.HeavyRun.Queue do
  @moduledoc """
  Heavy runs queued first come, first served (`testing/FR-1239` to
  `testing/FR-1241`). A run is a ticket, `ID.json` in the queue directory
  beside the seat records, and a runner started at enqueue: it waits until its
  ticket is the oldest admissible one and a seat is free, takes the seat as
  `Gatehouse.HeavyRun` does, runs the command with its timeout counted from
  then, and writes the exit code into the ticket. Every reader and writer of
  the tickets holds the queue lock, the loopback port 31 below the first seat,
  so the kernel frees it with its holder. A ticket is `queued`, `running`,
  `ended` or `lost`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.{DockerDisk, Records}

  @poll_ms 1_000
  @lock_retry_ms 20
  @lock_offset 31
  @launch_grace_s 30
  @keep_s 7 * 24 * 3600
  @kill_grace_ms 10_000
  @lost_exit 75
  @timeout_exit 124
  @tail_lines 40

  @doc "This machine's queue directory, one per first seat port."
  @spec dir() :: Path.t()
  def dir, do: Path.join(Records.state_dir(), "gatehouse/queue-#{HeavyRun.port()}")

  @doc """
  Records a run and starts its runner, returning its id at once. `after:` an
  id of a run that must end first; `timeout_ms:` the run's time from its
  admission; `root:` the checkout its wait event and disk floor are read in.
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
      "timeout_ms" => opts[:timeout_ms],
      "enqueued" => now,
      "state" => "queued"
    }

    launch(queue, ticket)
    id
  end

  @doc """
  Blocks until run `id` ends and returns its exit code, 75 for a `lost` run or
  124 at `deadline_ms:`, which leaves the run where it is. It prints the last
  40 lines of the run's log, or with `follow: true` the whole log as it grows.
  """
  @spec wait(String.t(), keyword()) :: {:ok, integer()} | {:error, String.t()}
  def wait(id, opts \\ []) do
    queue = dir()
    deadline = opts[:deadline_ms] && now_ms() + opts[:deadline_ms]

    if read(queue, id),
      do: {:ok, watch(queue, id, deadline, if(opts[:follow], do: 0))},
      else: {:error, "no run with id #{id}"}
  end

  defp watch(queue, id, deadline, offset) do
    ticket = locked(queue, fn -> queue |> tend(false) |> Enum.find(&(&1["id"] == id)) end)
    offset = follow(queue, id, offset)

    cond do
      ticket["state"] in ["ended", "lost"] ->
        if offset == nil, do: IO.write(tail(queue, id))
        code = if ticket["state"] == "lost", do: @lost_exit, else: ticket["exit"]
        IO.puts(:stderr, "heavy run #{id}: #{ending(ticket)}")
        code

      deadline && now_ms() >= deadline ->
        IO.puts(:stderr, "heavy run #{id}: still #{ticket["state"]} at the deadline")
        @timeout_exit

      true ->
        Process.sleep(@poll_ms)
        watch(queue, id, deadline, offset)
    end
  end

  defp ending(%{"state" => "lost"}), do: "lost, its runner died before it ended"
  defp ending(%{"timed_out" => true} = ticket), do: "timed out, exit #{ticket["exit"]}"
  defp ending(ticket), do: "exit #{ticket["exit"]}"

  defp follow(_queue, _id, nil), do: nil

  defp follow(queue, id, offset) do
    case File.open(log_path(queue, id), [:read, :binary]) do
      {:ok, file} ->
        {:ok, _} = :file.position(file, offset)
        text = IO.binread(file, :eof)
        File.close(file)

        case text do
          text when is_binary(text) ->
            IO.write(text)
            offset + byte_size(text)

          _ ->
            offset
        end

      {:error, _} ->
        offset
    end
  end

  defp tail(queue, id) do
    case File.read(log_path(queue, id)) do
      {:ok, text} ->
        text |> String.split("\n") |> Enum.take(-(@tail_lines + 1)) |> Enum.join("\n")

      {:error, _} ->
        ""
    end
  end

  @doc "The holders with their run time, then the queue in admission order."
  @spec status() :: String.t()
  def status do
    queue = dir()
    tickets = locked(queue, fn -> tend(queue, false) end)
    now = System.os_time(:microsecond)
    running = Enum.filter(tickets, &(&1["state"] == "running"))
    queued = Enum.filter(tickets, &(&1["state"] == "queued"))

    holders =
      for ticket <- running,
          do: "  #{ticket["id"]}  running #{since(now, ticket["admitted"])}  #{label(ticket)}"

    waiting =
      for {ticket, index} <- Enum.with_index(queued, 1) do
        after_id = if ticket["after"], do: "  after #{ticket["after"]}", else: ""

        "  #{index}. #{ticket["id"]}  waiting #{since(now, ticket["enqueued"])}#{after_id}  #{label(ticket)}"
      end

    Enum.join(["holders:" | none(holders)] ++ ["queue:" | none(waiting)], "\n")
  end

  defp none([]), do: ["  none"]
  defp none(lines), do: lines

  defp since(now, then) do
    seconds = div(now - then, 1_000_000)
    "#{div(seconds, 60)}m #{String.pad_leading(Integer.to_string(rem(seconds, 60)), 2, "0")}s"
  end

  @doc """
  The boot pass (`testing/FR-1241`): in every queue of this account a run
  whose runner is gone is `lost`, and every queued run gets its runner back.
  """
  @spec boot() :: :ok
  def boot do
    for queue <- Path.wildcard(Path.join(Records.state_dir(), "gatehouse/queue-*")),
        File.dir?(queue),
        do: locked(queue, fn -> tend(queue, true) end)

    :ok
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
    tickets = tend(queue, false)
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

    deadline = ticket["timeout_ms"] && now_ms() + ticket["timeout_ms"]
    collect(port, deadline)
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
        IO.puts("heavy run: the run's timeout passed; stopping it")
        {:os_pid, pid} = Port.info(port, :os_pid)
        System.cmd("kill", ["-TERM", Integer.to_string(pid)], stderr_to_stdout: true)
        stopped(port, pid)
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

  # Under the queue lock: a running ticket whose runner is gone is `lost`,
  # tickets ended a week ago go, and the first admissible ticket gets its
  # runner back if it has none; on `boot?` every queued ticket does, one
  # launched just before the reboot too. A second runner of a ticket finds
  # the first's pid when it claims and leaves.
  defp tend(queue, boot?) do
    now = System.os_time(:second)

    tickets =
      for ticket <- tickets(queue), kept?(queue, ticket, now) do
        if ticket["state"] == "running" and not alive?(ticket) do
          lost = Map.merge(ticket, %{"state" => "lost", "ended" => System.os_time(:microsecond)})
          :ok = write(queue, lost)
          lost
        else
          ticket
        end
      end

    stalled = if boot?, do: queued(tickets), else: List.wrap(next(tickets))

    for ticket <- stalled,
        boot? or not starting?(ticket, now),
        not alive?(ticket),
        do: launch(queue, ticket)

    tickets(queue)
  end

  defp kept?(queue, %{"state" => state, "ended" => ended} = ticket, now)
       when state in ["ended", "lost"] do
    if now - div(ended, 1_000_000) > @keep_s do
      File.rm(ticket_path(queue, ticket["id"]))
      File.rm(log_path(queue, ticket["id"]))
      false
    else
      true
    end
  end

  defp kept?(_queue, _ticket, _now), do: true

  defp starting?(%{"pid" => pid, "launched" => launched}, now) when pid in [nil, ""],
    do: now - launched < @launch_grace_s

  defp starting?(_ticket, _now), do: false

  defp queued(tickets), do: Enum.filter(tickets, &(&1["state"] == "queued"))

  # The oldest queued ticket whose `after` run has ended, is lost or is gone.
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

  defp now_ms, do: System.monotonic_time(:millisecond)
end
