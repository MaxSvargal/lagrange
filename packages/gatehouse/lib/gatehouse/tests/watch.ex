defmodule Gatehouse.Tests.Watch do
  @moduledoc """
  Keeps a test lane within the machine and the checkout: its process tree
  is killed past an RSS cap (`testing/FR-904`), and a run that leaves new
  untracked files or a link back into the checkout fails (`testing/FR-905`).
  """
  @moduledoc tier: :internal

  @mb 1024 * 1024
  @cap 4096 * @mb
  @sample_ms 1000
  @allowed ~w(_build deps tmp node_modules cover .collections)

  @doc "The lane RSS cap: `GATEHOUSE_LANE_RSS_CAP` (MB), else 4 GB."
  def cap do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_LANE_RSS_CAP") || "") do
      {mb, ""} when mb > 0 -> mb * @mb
      _ -> @cap
    end
  end

  @doc """
  Runs `argv` with `opts` `cd:` and `env:`, sampling its process tree's RSS;
  past `cap` bytes the tree is killed. `{status, peak, :ok | :killed}`. With
  `cpu: pid`, `pid` is sent `{:lane_cpu, ms}` at the end, the CPU time the
  tree's processes had used at their last samples (`testing/FR-1242`). With
  `usage: {pool, lane}`, `pool` is sent `{:cpu, lane, ms}`, that time so far,
  at each sample, so the slot pool counts what a starting lane uses
  (`testing/FR-1305`). With `hwm: fun`, `fun` is called at the end with the
  command's OS process's peak resident bytes, its last `VmHWM` reading on
  Linux, when one was read.

  Once the command has exited, every process it left running is ended
  (`testing/FR-1522`): each one of the account whose environment holds
  `GATEHOUSE_LANE_RUN` with the value `env:` gave it, and each one seen in
  the tree at a sample that still runs with the same start time. Their
  groups get TERM, then KILL after 2 s, then each one KILL by pid. With
  `leftovers: fun`, `fun` is called with what was found, as
  `%{pid:, command:, cwd:}` maps, before they are ended.
  """
  def cmd([program | args], opts, cap \\ cap()) do
    port =
      Port.open({:spawn_executable, System.find_executable(program) || program}, [
        :binary,
        :exit_status,
        args: args,
        cd: Keyword.fetch!(opts, :cd),
        env: Enum.map(Keyword.get(opts, :env, []), &port_env/1)
      ])

    # ⚠️ A command that exits before this line closes its port: `Port.info/2`
    # answers nil, but the exit status is already in the mailbox.
    case Port.info(port, :os_pid) do
      {:os_pid, pid} ->
        {status, peak, watched, cpu, hwm, sampled} =
          watch(port, {pid, cap, opts[:usage], opts[:hwm]}, {0, %{}, nil, %{}})

        end_leftovers(sampled, marker(opts), opts[:leftovers])
        report_cpu({status, peak, watched, cpu, hwm}, opts[:cpu])

      nil ->
        result = exited(port)
        end_leftovers(%{}, marker(opts), opts[:leftovers])
        result
    end
  end

  defp report_cpu({status, peak, watched, cpu, {hwm, bytes}}, to) do
    if to, do: send(to, {:lane_cpu, cpu |> Map.values() |> Enum.sum()})
    if hwm && bytes, do: hwm.(bytes)
    {status, peak, watched}
  end

  defp marker(opts) do
    Enum.find_value(Keyword.get(opts, :env, []), fn
      {"GATEHOUSE_LANE_RUN", value} when is_binary(value) and value != "" -> value
      _ -> nil
    end)
  end

  @grace_ms 2000
  @poll_ms 100

  # testing/FR-1522, design D1 and D2: the marked and the sampled processes
  # still running, ended group first, then by pid.
  defp end_leftovers(sampled, nil, _report) when map_size(sampled) == 0, do: :ok

  defp end_leftovers(sampled, marker, report) do
    table = processes()
    same = for {pid, start} <- sampled, match?(%{start: ^start}, table[pid]), do: pid
    own = String.to_integer(System.pid())

    left =
      Enum.uniq(same ++ marked(marker, table))
      |> Enum.filter(&(&1 > 1 and &1 != own and not shared?(table[&1].command)))

    if left != [] do
      if report, do: report.(Enum.map(left, &describe(&1, table)))
      groups = left |> Enum.map(&table[&1].pgid) |> Enum.uniq()
      Enum.each(groups, &Gatehouse.Signal.group(&1, "TERM"))
      await_gone(left, table, @grace_ms)
      Enum.each(groups, &Gatehouse.Signal.group(&1, "KILL"))

      rest = for pid <- still_running(left, table), table[pid].pgid != pid, do: pid
      if rest != [], do: System.cmd("kill", ["-KILL" | Enum.map(rest, &Integer.to_string/1)])
    end

    :ok
  end

  # The first distributed VM on a host starts `epmd`, which every other VM of
  # the account then uses; ending it would unregister their nodes.
  defp shared?(command),
    do: command |> String.split(" ", parts: 2) |> hd() |> Path.basename() == "epmd"

  defp await_gone(pids, table, left_ms) do
    if left_ms > 0 and still_running(pids, table) != [] do
      receive do
      after
        @poll_ms -> await_gone(pids, table, left_ms - @poll_ms)
      end
    else
      :ok
    end
  end

  defp still_running(pids, table) do
    now = processes()
    for pid <- pids, now[pid] && now[pid].start == table[pid].start, do: pid
  end

  defp describe(pid, table), do: %{pid: pid, command: table[pid].command, cwd: cwd(pid)}

  @doc false
  # Every live process: its group, start time and command. Zombies are left out.
  # ⚠️ `lstart` is five words, so the command after it is the rest of the line.
  def processes do
    {out, _} = System.cmd("ps", ["-A", "-ww", "-o", "pid=,pgid=,state=,lstart=,command="])

    for line <- String.split(out, "\n"),
        [pid, pgid, state, w, m, d, t, y | command] <- [String.split(line)],
        not String.starts_with?(state, "Z"),
        {pid, ""} <- [Integer.parse(pid)],
        {pgid, ""} <- [Integer.parse(pgid)],
        into: %{} do
      {pid,
       %{pgid: pgid, start: Enum.join([w, m, d, t, y], " "), command: Enum.join(command, " ")}}
    end
  end

  defp marked(nil, _table), do: []

  defp marked(marker, table) do
    needle = "GATEHOUSE_LANE_RUN=" <> marker

    case :os.type() do
      {:unix, :linux} ->
        for pid <- Map.keys(table),
            {:ok, environ} <- [File.read("/proc/#{pid}/environ")],
            needle in String.split(environ, <<0>>),
            do: pid

      _ ->
        {out, _} = System.cmd("ps", ["-E", "-ww", "-x", "-o", "pid=,command="])

        for line <- String.split(out, "\n"),
            needle in String.split(line),
            [pid | _] <- [String.split(line)],
            {pid, ""} <- [Integer.parse(pid)],
            Map.has_key?(table, pid),
            do: pid
    end
  end

  defp cwd(pid) do
    with {:error, _} <- File.read_link("/proc/#{pid}/cwd") do
      case System.cmd("lsof", ["-a", "-p", Integer.to_string(pid), "-d", "cwd", "-Fn"],
             stderr_to_stdout: true
           ) do
        {out, 0} -> Enum.find_value(String.split(out, "\n"), "?", &cwd_line/1)
        _ -> "?"
      end
    else
      {:ok, dir} -> dir
    end
  end

  defp cwd_line("n" <> dir), do: dir
  defp cwd_line(_line), do: nil

  @doc false
  def exited(port) do
    receive do
      {^port, {:exit_status, status}} -> {status, 0, :ok}
      {^port, {:data, _}} -> exited(port)
    after
      5000 -> {1, 0, :ok}
    end
  end

  defp port_env({key, nil}), do: {~c"#{key}", false}
  defp port_env({key, value}), do: {~c"#{key}", ~c"#{value}"}

  # ⚠️ `cpu` keeps each process's CPU milliseconds at its last sample, so a process that
  # has exited still counts what it used. `sampled` keeps each pid seen at a sample
  # with its start time (`testing/FR-1522`).
  defp watch(port, {pid, cap, report, hwm} = tree, {peak, cpu, bytes, sampled} = seen) do
    receive do
      {^port, {:exit_status, status}} -> {status, peak, :ok, cpu, {hwm, bytes}, sampled}
      {^port, {:data, _}} -> watch(port, tree, seen)
    after
      @sample_ms ->
        usage = usage(pid)
        peak = max(peak, usage |> Map.values() |> Enum.map(&elem(&1, 0)) |> Enum.sum())
        cpu = Enum.reduce(usage, cpu, fn {p, {_rss, ms, _}}, acc -> Map.put(acc, p, ms) end)
        sampled = Enum.reduce(usage, sampled, fn {p, {_, _, at}}, acc -> Map.put(acc, p, at) end)
        report_usage(report, cpu)
        bytes = if hwm, do: Gatehouse.Budget.peak_rss(pid) || bytes, else: bytes

        if peak > cap do
          System.cmd("kill", ["-9" | Enum.map(Map.keys(usage), &Integer.to_string/1)])
          drain(port)
          {137, peak, :killed, cpu, {hwm, bytes}, sampled}
        else
          watch(port, tree, {peak, cpu, bytes, sampled})
        end
    end
  end

  defp report_usage(nil, _cpu), do: :ok

  defp report_usage({pool, lane}, cpu),
    do: send(pool, {:cpu, lane, cpu |> Map.values() |> Enum.sum()})

  defp drain(port) do
    receive do
      {^port, {:exit_status, _}} -> :ok
      {^port, {:data, _}} -> drain(port)
    after
      5000 -> :ok
    end
  end

  @doc "The processes under `root` (itself included) with their RSS in bytes."
  def tree(root), do: Map.new(usage(root), fn {pid, {rss, _cpu, _start}} -> {pid, rss} end)

  # ⚠️ `lstart` is five words, so it goes last.
  defp usage(root) do
    {out, _} = System.cmd("ps", ["-A", "-o", "pid=,ppid=,rss=,time=,lstart="])

    rows =
      for line <- String.split(out, "\n"),
          [pid, ppid, rss, time | start] <- [String.split(line)],
          do:
            {String.to_integer(pid), String.to_integer(ppid),
             {String.to_integer(rss) * 1024, cpu_ms(time), Enum.join(start, " ")}}

    children = Enum.group_by(rows, &elem(&1, 1))
    by_pid = Map.new(rows, fn {pid, _, rss} -> {pid, rss} end)
    descend([root], children, %{}, by_pid)
  end

  defp descend([], _children, acc, _by_pid), do: acc

  defp descend([pid | rest], children, acc, by_pid) do
    if Map.has_key?(acc, pid) or not Map.has_key?(by_pid, pid) do
      descend(rest, children, acc, by_pid)
    else
      kids = for {kid, _, _} <- Map.get(children, pid, []), do: kid
      descend(kids ++ rest, children, Map.put(acc, pid, by_pid[pid]), by_pid)
    end
  end

  @doc false
  # `ps`'s `time`: `[DD-]HH:MM:SS` on Linux, `MM:SS.ss` or `HH:MM:SS.ss` on macOS.
  def cpu_ms(time) do
    {days, clock} =
      case String.split(time, "-") do
        [days, clock] -> {String.to_integer(days), clock}
        [clock] -> {0, clock}
      end

    seconds =
      clock
      |> String.split(":")
      |> Enum.reduce(0.0, fn part, acc -> acc * 60 + elem(Float.parse(part), 0) end)

    round((days * 86_400 + seconds) * 1000)
  end

  @doc "The untracked and ignored paths of the checkout at `root` outside the build trees."
  def untracked(root) do
    case System.cmd("git", ["status", "--porcelain", "--ignored", "-z"], cd: root) do
      {out, 0} ->
        for entry <- String.split(out, <<0>>, trim: true),
            [code, path] <- [String.split(entry, " ", parts: 2)],
            code in ["??", "!!"],
            not Enum.any?(Path.split(path), &(&1 in @allowed)),
            into: MapSet.new(),
            do: path

      _ ->
        MapSet.new()
    end
  end

  defp physical(dir) do
    case System.cmd("pwd", ["-P"], cd: dir) do
      {out, 0} -> String.trim(out)
      _ -> dir
    end
  end

  @doc "The links under `dir` back to a directory of the checkout at `root` that holds them."
  def loops(dir, root) do
    {out, _} = System.cmd("find", [dir, "-type", "l"], stderr_to_stdout: true)
    [logical, real] = Enum.map([root, physical(root)], &(String.trim_trailing(&1, "/") <> "/"))

    for link <- String.split(out, "\n", trim: true),
        {:ok, target} <- [File.read_link(link)],
        target = Path.expand(target, Path.dirname(link)) <> "/",
        String.starts_with?(target, [logical, real]),
        here = Path.dirname(link) <> "/",
        Enum.any?(
          [here, String.replace_prefix(here, logical, real)],
          &String.starts_with?(&1, target)
        ),
        do: link
  end
end
