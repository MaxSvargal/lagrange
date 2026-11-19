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
    case Integer.parse(System.get_env("GATEHOUSE_LANE_RSS_CAP", "")) do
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

    # A command that exits before this line closes its port: `Port.info/2`
    # answers nil, but the exit status is already in the mailbox.
    case Port.info(port, :os_pid) do
      {:os_pid, pid} ->
        port
        |> watch({pid, cap, opts[:usage], opts[:hwm]}, {0, %{}, nil})
        |> report_cpu(opts[:cpu])

      nil ->
        exited(port)
    end
  end

  defp report_cpu({status, peak, watched, cpu, {hwm, bytes}}, to) do
    if to, do: send(to, {:lane_cpu, cpu |> Map.values() |> Enum.sum()})
    if hwm && bytes, do: hwm.(bytes)
    {status, peak, watched}
  end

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

  # `cpu` keeps each process's CPU milliseconds at its last sample, so a
  # process that has exited still counts what it used.
  defp watch(port, {pid, cap, report, hwm} = tree, {peak, cpu, bytes} = seen) do
    receive do
      {^port, {:exit_status, status}} -> {status, peak, :ok, cpu, {hwm, bytes}}
      {^port, {:data, _}} -> watch(port, tree, seen)
    after
      @sample_ms ->
        usage = usage(pid)
        peak = max(peak, usage |> Map.values() |> Enum.map(&elem(&1, 0)) |> Enum.sum())
        cpu = Enum.reduce(usage, cpu, fn {p, {_rss, ms}}, acc -> Map.put(acc, p, ms) end)
        report_usage(report, cpu)
        bytes = if hwm, do: Gatehouse.Budget.peak_rss(pid) || bytes, else: bytes

        if peak > cap do
          System.cmd("kill", ["-9" | Enum.map(Map.keys(usage), &Integer.to_string/1)])
          drain(port)
          {137, peak, :killed, cpu, {hwm, bytes}}
        else
          watch(port, tree, {peak, cpu, bytes})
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
  def tree(root), do: Map.new(usage(root), fn {pid, {rss, _cpu}} -> {pid, rss} end)

  defp usage(root), do: usages([root])[root]

  @doc false
  # The processes under each of `roots` (itself included) with their RSS in
  # bytes and CPU time in milliseconds, from one `ps`.
  def usages(roots) do
    {out, _} = System.cmd("ps", ["-A", "-o", "pid=,ppid=,rss=,time="])

    rows =
      for line <- String.split(out, "\n"),
          [pid, ppid, rss, time] <- [String.split(line)],
          do:
            {String.to_integer(pid), String.to_integer(ppid),
             {String.to_integer(rss) * 1024, cpu_ms(time)}}

    children = Enum.group_by(rows, &elem(&1, 1))
    by_pid = Map.new(rows, fn {pid, _, rss} -> {pid, rss} end)
    Map.new(roots, &{&1, descend([&1], children, %{}, by_pid)})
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
