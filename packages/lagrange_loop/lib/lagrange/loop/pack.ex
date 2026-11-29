defmodule Lagrange.Loop.Pack do
  @moduledoc """
  A coder task's context pack (`coding-loop/FR-1872`): what the runner
  already knows of one task, composed once and placed in the coder's first
  message so the coder spends no rounds finding it. The pack holds the
  task's own text (only when no skill carries it), the requirement and
  scenario lines the task names, each file and test the task or its change's
  `contract.yaml` names as a path with the line spans of the modules the
  task names and the lines of the functions it names, and the task's last
  red. Built from files only, in that order, and cut at a line boundary at
  `loop: [pack_bytes:]` bytes (`coding-loop/FR-1873`); `0` turns it off.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Handoff

  @module ~r/^(\s*)defmodule\s+([A-Z][\w.]*)/
  @fun ~r/`?([a-z_][a-z0-9_?!]*)\/(\d+)`?/
  @tag ~r/[a-z0-9-]+\/FR-\d+\/S\d+/
  @red_bytes 400
  @spans 6

  @doc """
  The pack of `task` in `worktree`: `opts` holds `:cap` (bytes, default
  `6000`), `:red` (the task's last red, a string or nil) and `:text`
  (whether the pack carries the task text and its scenarios, default
  `false`).
  """
  @spec build(Path.t(), map(), keyword()) :: String.t()
  def build(worktree, task, opts \\ []) do
    cap = Keyword.get(opts, :cap, 6000)

    if cap <= 0 do
      ""
    else
      blocks =
        text(worktree, task, Keyword.get(opts, :text, false)) ++
          red(Keyword.get(opts, :red)) ++ files(worktree, task)

      fit(["## Context pack", "" | blocks], cap)
    end
  end

  defp text(_worktree, _task, false), do: []

  defp text(worktree, task, true) do
    brief = Handoff.brief(worktree, task.change, task.text)
    ["Task #{task.id}: #{String.trim(task.text)}", ""] ++ if(brief == "", do: [], else: [brief])
  end

  defp red(nil), do: []
  defp red(""), do: []

  defp red(red) do
    line = red |> String.split("\n", trim: true) |> List.first("")
    ["Last red of this task: " <> cut(line, @red_bytes), ""]
  end

  defp files(worktree, task) do
    lines =
      task
      |> Map.get(:paths, [])
      |> Enum.map(&resolve(worktree, &1, Map.get(task, :apps, [])))
      |> Enum.uniq()
      |> Enum.map(&describe(worktree, &1, task.text))

    case lines do
      [] -> []
      lines -> ["Files and tests the task names (path, lines, spans):" | lines]
    end
  end

  defp resolve(worktree, path, apps) do
    candidates =
      [path] ++ Enum.flat_map(apps, &["packages/#{&1}/#{path}", "apps/#{&1}/#{path}"])

    Enum.find(candidates, path, &File.regular?(Path.join(worktree, &1)))
  end

  defp describe(worktree, path, text) do
    case File.read(Path.join(worktree, path)) do
      {:ok, body} ->
        lines = body |> String.trim_trailing("\n") |> String.split("\n")
        ["- `#{path}` #{length(lines)} lines" | detail(path, lines, text)] |> Enum.join("; ")

      {:error, _} ->
        "- `#{path}` not in the tree (a new file)"
    end
  end

  defp detail(path, lines, text) do
    if String.ends_with?(path, "_test.exs"),
      do: scenarios(lines, text),
      else: modules(lines, text) ++ funs(lines, text)
  end

  defp modules(lines, text) do
    found =
      for {line, n} <- Enum.with_index(lines, 1),
          [_, indent, name] <- [Regex.run(@module, line)],
          do: {n, String.length(indent), name}

    named = Enum.filter(found, fn {_, _, name} -> names?(text, name) end)

    for {n, indent, name} <- Enum.take(if(named == [], do: found, else: named), @spans) do
      stop =
        Enum.find_value(found, length(lines), fn {m, i, _} ->
          if m > n and i <= indent, do: m - 1
        end)

      "`#{name}` #{n}-#{stop}"
    end
  end

  defp names?(text, name) do
    last = name |> String.split(".") |> List.last()

    String.contains?(text, name) or
      Regex.match?(~r/(?<![\w.])#{Regex.escape(last)}(?![\w])/, text)
  end

  defp funs(lines, text) do
    for [_, name, arity] <- Regex.scan(@fun, text) |> Enum.uniq(),
        n = Enum.find_index(lines, &Regex.match?(~r/^\s*defp?\s+#{Regex.escape(name)}\b/, &1)),
        do: "`#{name}/#{arity}` at #{n + 1}"
  end

  defp scenarios(lines, text) do
    ids = @tag |> Regex.scan(text) |> List.flatten() |> Enum.uniq()

    for id <- ids,
        n = Enum.find_index(lines, &String.contains?(&1, id)),
        do: "`#{id}` at #{n + 1}"
  end

  defp fit(lines, cap) do
    {kept, _used, left} =
      Enum.reduce(lines, {[], 0, 0}, fn line, {kept, used, left} ->
        size = byte_size(line) + 1

        if left == 0 and used + size <= cap,
          do: {[line | kept], used + size, 0},
          else: {kept, used, left + 1}
      end)

    body = kept |> Enum.reverse() |> Enum.join("\n")
    if left == 0, do: body, else: body <> "\n(pack cut at #{cap} bytes, #{left} lines left out)"
  end

  defp cut(text, max) when byte_size(text) <= max, do: text

  defp cut(text, max),
    do: binary_part(text, 0, max) |> String.chunk(:valid) |> hd() |> Kernel.<>("...")
end
