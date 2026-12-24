defmodule Ops.Gates.SourceRules.CommentBudget do
  @moduledoc """
  Reports, never refuses, the comment budget of `docs/agents/conventions.md`
  ("Comments"): a moduledoc over 8 lines in a file the diff adds a line to,
  unless it holds a code example, and a `#` or `⚠️` block over its size the
  diff adds a line to. `lint.comments:long` in a block or directly above a
  moduledoc, and a Mix task's moduledoc, exempt it.
  """

  @behaviour Gatehouse.SourceRules

  @source ~r{^packages/[^/]+/(lib/.+\.ex|test/.+\.exs)$}
  @long "lint.comments:long"
  @opener ~s(@moduledoc """)
  @doc_lines 8
  # A fence, `iex>`, or a line four deeper than the text after a blank one that is no list item.
  @example ~r/^ *(```|iex>)|(?:\A|\n) *\n {6,}(?![ *-]|\d+\.)/m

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
        touched == :all or Map.has_key?(overrun, :whole_file) or
          Enum.any?(touched, &(&1 in line..to)),
        do: %{file: file, line: line, message: overrun.message, report: true}
  end

  defp of_file(root, file) do
    mix_task? = String.contains?(file, "/lib/mix/tasks/")

    root
    |> Path.join(file)
    |> File.read!()
    |> String.split("\n")
    |> blocks()
    |> Enum.flat_map(fn
      {:doc, from, to, texts, tagged?} ->
        if length(texts) > @doc_lines and not tagged? and not mix_task? and
             not (texts |> Enum.reverse() |> Enum.join("\n") =~ @example),
           do: [
             %{
               line: from,
               to: to,
               whole_file: true,
               message:
                 "moduledoc of #{length(texts)} lines is over the budget of #{@doc_lines}: keep its job and requirement id, " <>
                   "or show a code example where it is a guide"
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
        scan(rest, {:doc, n, tagged?, []}, [], flush(run, acc))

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

  defp scan([{text, n} | rest], {:doc, from, tagged?, texts}, run, acc) do
    if String.starts_with?(String.trim(text), ~s(""")),
      do: scan(rest, :code, run, [{:doc, from, n, texts, tagged?} | acc]),
      else: scan(rest, {:doc, from, tagged?, [text | texts]}, run, acc)
  end

  defp flush([], acc), do: acc

  defp flush(run, acc) do
    run = Enum.reverse(run)
    [{:comment, elem(hd(run), 0), elem(List.last(run), 0), Enum.map(run, &elem(&1, 1))} | acc]
  end

  defp added(root), do: Gatehouse.ChangedFiles.added_lines(root, ["*.ex", "*.exs"])
end
