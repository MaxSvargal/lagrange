defmodule Ops.Gates.SourceRules.CommentBudget do
  @moduledoc """
  A block over the comment budget the diff adds a line to is refused
  (`docs/agents/conventions.md`, "Comments"): a moduledoc over 40 lines in
  `lib` or 25 in `test`, a run of `#` lines over 12, a `⚠️` warning (its line
  to the next `⚠️` or the end of its block) over 3 lines, a second `⚠️` in
  one block. `lint.comments:long` in a block, directly above a moduledoc, and
  a Mix task's moduledoc exempt it. Lines added since `HEAD` count, untracked
  files whole.
  """

  @behaviour Gatehouse.SourceRules

  @source ~r{^packages/[^/]+/(lib/.+\.ex|test/.+\.exs)$}
  @long "lint.comments:long"
  @opener ~s(@moduledoc """)

  @impl true
  def rules, do: [%{name: "comment_budget", check: &check/1}]

  @doc "Every block of `files` (paths relative to `root`) over the budget, touched or not."
  def overruns(root, files) do
    for file <- files, File.regular?(Path.join(root, file)), overrun <- of_file(root, file) do
      Map.put(overrun, :file, file)
    end
  end

  defp check(root) do
    for {file, touched} <- added(root),
        file =~ @source,
        %{line: line, to: to} = overrun <- overruns(root, [file]),
        touched == :all or Enum.any?(touched, &(&1 in line..to)),
        do: %{file: file, line: line, message: overrun.message}
  end

  defp of_file(root, file) do
    limit = if String.contains?(file, "/test/"), do: 25, else: 40
    mix_task? = String.contains?(file, "/lib/mix/tasks/")

    root
    |> Path.join(file)
    |> File.read!()
    |> String.split("\n")
    |> blocks()
    |> Enum.flat_map(fn
      {:doc, from, to, count, tagged?} ->
        if count > limit and not tagged? and not mix_task?,
          do: [
            %{
              line: from,
              to: to,
              message:
                "moduledoc of #{count} lines is over the budget of #{limit}: trim it, or put `# #{@long}` above it"
            }
          ],
          else: []

      {:comment, from, to, texts} ->
        if Enum.any?(texts, &String.contains?(&1, @long)), do: [], else: comment(from, to, texts)
    end)
  end

  defp comment(from, to, texts) do
    warnings = for {text, i} <- Enum.with_index(texts), String.contains?(text, "⚠️"), do: i
    ends = Enum.drop(warnings, 1) ++ [length(texts)]
    long = for {w, e} <- Enum.zip(warnings, ends), e - w > 3, do: e - w

    [
      length(texts) > 12 &&
        "comment block of #{length(texts)} lines is over the budget of 12: trim it, or add `# #{@long}`",
      length(warnings) > 1 && "a second `⚠️` in one block: one warning per block",
      long != [] && "a `⚠️` warning of #{hd(long)} lines is over the budget of 3: trim it"
    ]
    |> Enum.filter(& &1)
    |> Enum.map(&%{line: from, to: to, message: &1})
  end

  defp blocks(lines), do: scan(Enum.with_index(lines, 1), :code, [], [])

  defp scan([], _mode, run, acc), do: flush(run, acc) |> Enum.reverse()

  defp scan([{text, n} | rest], :code, run, acc) do
    t = String.trim(text)

    cond do
      t == @opener ->
        tagged? = match?([{m, _} | _] when m == n - 1, run) and elem(hd(run), 1) =~ @long
        scan(rest, {:doc, n, tagged?, 0}, [], flush(run, acc))

      String.starts_with?(t, "#") ->
        scan(rest, :code, [{n, t} | run], acc)

      String.ends_with?(t, ~s(""")) ->
        scan(rest, :heredoc, [], flush(run, acc))

      true ->
        scan(rest, :code, [], flush(run, acc))
    end
  end

  defp scan([{text, _n} | rest], :heredoc, run, acc) do
    mode = if String.starts_with?(String.trim(text), ~s(""")), do: :code, else: :heredoc
    scan(rest, mode, run, acc)
  end

  defp scan([{text, n} | rest], {:doc, from, tagged?, count}, run, acc) do
    if String.starts_with?(String.trim(text), ~s(""")),
      do: scan(rest, :code, run, [{:doc, from, n, count, tagged?} | acc]),
      else: scan(rest, {:doc, from, tagged?, count + 1}, run, acc)
  end

  defp flush([], acc), do: acc

  defp flush(run, acc) do
    run = Enum.reverse(run)
    [{:comment, elem(hd(run), 0), elem(List.last(run), 0), Enum.map(run, &elem(&1, 1))} | acc]
  end

  defp added(root) do
    with {:ok, diff} <-
           git(root, ["diff", "-U0", "--no-color", "--no-renames", "HEAD", "--", "*.ex", "*.exs"]),
         {:ok, new} <-
           git(root, ["ls-files", "--others", "--exclude-standard", "--", "*.ex", "*.exs"]) do
      hunks(diff) ++ for(file <- String.split(new, "\n", trim: true), do: {file, :all})
    else
      {:error, _} -> []
    end
  end

  defp hunks(diff) do
    {files, _file} =
      diff
      |> String.split("\n")
      |> Enum.reduce({%{}, nil}, fn
        "+++ b/" <> file, {acc, _} ->
          {Map.put_new(acc, file, []), file}

        "+++ " <> _, {acc, _} ->
          {acc, nil}

        "@@ " <> rest, {acc, file} when file != nil ->
          [start, count] =
            case Regex.run(~r/\+(\d+)(?:,(\d+))?/, rest, capture: :all_but_first) do
              [start] -> [String.to_integer(start), 1]
              [start, count] -> [String.to_integer(start), String.to_integer(count)]
            end

          {Map.update!(acc, file, &(Enum.to_list(start..(start + count - 1)//1) ++ &1)), file}

        _line, acc ->
          acc
      end)

    Map.to_list(files)
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, _} -> {:error, out}
    end
  end
end
