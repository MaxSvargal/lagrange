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
  past `cap` bytes the tree is killed. `{status, peak, :ok | :killed}`.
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
      {:os_pid, pid} -> watch(port, pid, cap, 0)
      nil -> exited(port)
    end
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

  defp watch(port, pid, cap, peak) do
    receive do
      {^port, {:exit_status, status}} -> {status, peak, :ok}
      {^port, {:data, _}} -> watch(port, pid, cap, peak)
    after
      @sample_ms ->
        tree = tree(pid)
        peak = max(peak, rss(tree))

        if peak > cap do
          System.cmd("kill", ["-9" | Enum.map(Map.keys(tree), &Integer.to_string/1)])
          drain(port)
          {137, peak, :killed}
        else
          watch(port, pid, cap, peak)
        end
    end
  end

  defp drain(port) do
    receive do
      {^port, {:exit_status, _}} -> :ok
      {^port, {:data, _}} -> drain(port)
    after
      5000 -> :ok
    end
  end

  @doc "The processes under `root` (itself included) with their RSS in bytes."
  def tree(root) do
    {out, _} = System.cmd("ps", ["-A", "-o", "pid=,ppid=,rss="])

    rows =
      for line <- String.split(out, "\n"),
          [pid, ppid, rss] <- [String.split(line)],
          do: {String.to_integer(pid), String.to_integer(ppid), String.to_integer(rss) * 1024}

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

  defp rss(tree), do: tree |> Map.values() |> Enum.sum()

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
