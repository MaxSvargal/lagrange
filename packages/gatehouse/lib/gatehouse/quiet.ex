defmodule Gatehouse.Quiet do
  @moduledoc """
  The quiet forms of the commands a coder runs most (`coding-loop/FR-1651`):
  the lines of a compile or test run that name a problem, each with its
  `file:line`, the files a format run changed, and the end of a background
  job, each closed by one summary line that holds the run's exit.
  """

  @problem ~r/^\s*(warning|error):\s*(.*)$/
  @raised ~r/^\*\* \((\w+(?:\.\w+)*)\)\s*(.*)$/
  @location ~r/((?:[\w.\/-]+\/)?[\w.-]+\.(?:ex|exs|heex|eex|erl)):(\d+)/
  @failure ~r/^\s+\d+\) test .+\(.+\)$/
  @totals ~r/^\d+ (?:tests?|propert(?:y|ies)|doctests?)[^\n]*\d+ failures?.*$/
  @summary ~r/^quiet [a-z]+: exit (\d+|unknown)/
  @message_lines 8

  @doc """
  The problem lines of a compile's `output`: one line per warning or error,
  `FILE:LINE: warning: TEXT` when its block names a location, else
  `warning: TEXT`.
  """
  @spec problems(String.t()) :: [String.t()]
  def problems(output) do
    output
    |> lines()
    |> blocks(&problem_start?/1)
    |> Enum.map(&problem/1)
    |> Enum.uniq()
  end

  @doc """
  The failing tests of a test run's `output`: each failure's header, its
  location and up to #{@message_lines} lines of its message, then the
  problems of `problems/1` and the run's totals line.
  """
  @spec failures(String.t()) :: [String.t()]
  def failures(output) do
    lines = lines(output)

    tests =
      lines
      |> blocks(&Regex.match?(@failure, &1))
      |> Enum.flat_map(&failure/1)

    totals = for line <- lines, Regex.match?(@totals, line), do: String.trim(line)
    tests ++ problems(output) ++ totals
  end

  @doc "The summary line of a `kind` run that exited `status` with `counts` (`[{label, n}]`)."
  @spec summary(String.t(), integer() | :unknown, [{String.t(), non_neg_integer()}]) ::
          String.t()
  def summary(kind, status, counts) do
    rest = Enum.map_join(counts, "", fn {label, n} -> ", #{n} #{label}" end)
    "quiet #{kind}: exit #{status}#{rest}"
  end

  @doc "The exit a job's `output` ends with in its summary line, or `:unknown`."
  @spec exit_of(String.t()) :: non_neg_integer() | :unknown
  def exit_of(output) do
    output
    |> lines()
    |> Enum.reverse()
    |> Enum.find_value(:unknown, fn line ->
      case Regex.run(@summary, line) do
        [_, "unknown"] -> :unknown
        [_, n] -> String.to_integer(n)
        nil -> nil
      end
    end)
  end

  @doc "The last `n` lines of `output`."
  @spec tail(String.t(), non_neg_integer()) :: [String.t()]
  def tail(output, n), do: output |> lines() |> Enum.take(-n)

  @doc """
  The stamp of each of `paths` under `root` that `changed/3` compares: the
  modification time, and the content hash of a file modified at or after
  `since` (posix seconds), whose time alone cannot show a second write.
  """
  @spec stamps(Path.t(), [Path.t()], integer()) :: %{Path.t() => term()}
  def stamps(root, paths, since) do
    for path <- paths, stat = stat(Path.join(root, path)), into: %{} do
      hash = if stat >= since, do: :erlang.md5(File.read!(Path.join(root, path)))
      {path, {stat, hash}}
    end
  end

  @doc "The paths whose stamp moved between `before` and `after_` (a hash taken anew where `before` held one)."
  @spec changed(Path.t(), map(), map()) :: [Path.t()]
  def changed(root, before, after_) do
    for {path, {mtime, hash}} <- before,
        moved?(root, path, mtime, hash, after_[path]),
        do: path
  end

  @doc """
  Whether a process of this user still holds `path` open: the `/proc` fd
  links of every process this user may read, or `lsof` where there is no
  `/proc`.
  """
  @spec held?(Path.t()) :: boolean()
  def held?(path) do
    target = Path.expand(path)

    case File.ls("/proc") do
      {:ok, entries} ->
        Enum.any?(entries, &(pid?(&1) and holds?(&1, target)))

      {:error, _} ->
        match?({_, 0}, System.cmd("lsof", ["-t", target], stderr_to_stdout: true))
    end
  end

  @doc "Whether the process `pid` is alive."
  @spec alive?(String.t()) :: boolean()
  def alive?(pid) do
    if File.dir?("/proc"),
      do: File.exists?("/proc/#{pid}"),
      else: match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))
  end

  defp moved?(_root, _path, _mtime, _hash, nil), do: true
  defp moved?(_root, _path, mtime, nil, {now, _}), do: now != mtime
  defp moved?(_root, _path, _mtime, hash, {_, now}) when is_binary(now), do: now != hash

  defp moved?(root, path, _mtime, hash, _after),
    do: :erlang.md5(File.read!(Path.join(root, path))) != hash

  defp stat(path) do
    case File.stat(path, time: :posix) do
      {:ok, %{type: :regular, mtime: mtime}} -> mtime
      _ -> nil
    end
  end

  defp pid?(entry), do: entry != "" and String.match?(entry, ~r/^\d+$/)

  defp holds?(pid, target) do
    dir = "/proc/#{pid}/fd"

    case File.ls(dir) do
      {:ok, fds} ->
        Enum.any?(fds, fn fd ->
          match?({:ok, ^target}, link(Path.join(dir, fd)))
        end)

      {:error, _} ->
        false
    end
  end

  defp link(path) do
    case :file.read_link(path) do
      {:ok, link} -> {:ok, List.to_string(link)}
      error -> error
    end
  end

  defp lines(output),
    do: output |> String.replace(~r/\e\[[0-9;]*[A-Za-z]/, "") |> String.split(~r/\r?\n/)

  defp problem_start?(line), do: Regex.match?(@problem, line) or Regex.match?(@raised, line)

  # The lines from each start line up to the next start line or blank line.
  defp blocks(lines, start?) do
    {blocks, open} =
      Enum.reduce(lines, {[], nil}, fn line, {blocks, open} ->
        cond do
          start?.(line) -> {close(blocks, open), [line]}
          open && String.trim(line) == "" -> {close(blocks, open), nil}
          open -> {blocks, [line | open]}
          true -> {blocks, nil}
        end
      end)

    blocks |> close(open) |> Enum.reverse()
  end

  defp close(blocks, nil), do: blocks
  defp close(blocks, open), do: [Enum.reverse(open) | blocks]

  defp problem([first | rest]) do
    {kind, text} =
      case Regex.run(@problem, first) do
        [_, kind, text] -> {kind, text}
        nil -> raised(first)
      end

    case Enum.find_value([first | rest], &location/1) do
      nil -> "#{kind}: #{String.trim(text)}"
      at -> "#{at}: #{kind}: #{String.trim(text)}"
    end
  end

  defp raised(line) do
    [_, error, text] = Regex.run(@raised, line)
    {"error", "(#{error}) #{text}"}
  end

  defp location(line) do
    case Regex.run(@location, line) do
      [_, file, n] -> "#{file}:#{n}"
      nil -> nil
    end
  end

  defp failure([header | rest]) do
    message =
      rest
      |> Enum.take_while(&(not String.match?(&1, ~r/^\s*stacktrace:/)))
      |> Enum.reject(&(String.trim(&1) == ""))
      |> Enum.take(@message_lines + 1)

    [String.trim(header) | Enum.map(message, &("    " <> String.trim(&1)))]
  end
end
