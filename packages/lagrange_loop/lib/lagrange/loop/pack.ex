defmodule Lagrange.Loop.Pack do
  @moduledoc """
  A coder task's context pack (`coding-loop/FR-1872`): what the runner
  already knows of one task, composed once and placed in the coder's first
  message so the coder spends no rounds finding it. Includes the last
  failure and the files and tests named by the task or contract, with
  line spans for the relevant modules, functions and scenarios. Callers
  without a task body can request the task and its scenarios too.
  The byte budget covers whole entries and the omission notice. Zero
  disables the pack (`coding-loop/FR-1873`).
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

      if blocks == [], do: "", else: fit(["## Context pack", "" | blocks], cap)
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
    ["Last red of this task: " <> preview(line), ""]
  end

  defp preview(line) do
    case String.split(line, " (fix: ", parts: 2) do
      [reason, fix] ->
        room = max(div(@red_bytes, 2), @red_bytes - byte_size(reason))
        suffix = cut(" (fix: " <> fix, room)
        cut(reason, @red_bytes - byte_size(suffix)) <> suffix

      [plain] ->
        cut(plain, @red_bytes)
    end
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
    if String.ends_with?(path, "_test.exs") do
      scenarios(lines, text)
    else
      functions = funs(lines, text)
      modules(lines, text, functions) ++ Enum.map(functions, &elem(&1, 1))
    end
  end

  defp modules(lines, text, functions) do
    found =
      for {line, n} <- Enum.with_index(lines, 1),
          [_, indent, name] <- [Regex.run(@module, line)],
          do: {n, String.length(indent), name}

    named = Enum.filter(found, fn {_, _, name} -> names?(text, name) end)

    by_latest = Enum.reverse(found)

    owners =
      for {line, _} <- functions,
          owner = Enum.find(by_latest, fn {n, _, _} -> n < line end),
          do: owner

    relevant = Enum.uniq(named ++ owners)
    selected = if relevant == [], do: Enum.take(found, @spans), else: relevant

    for {n, indent, name} <- selected do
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
        do: {n + 1, "`#{name}/#{arity}` at #{n + 1}"}
  end

  defp scenarios(lines, text) do
    ids = @tag |> Regex.scan(text) |> List.flatten() |> Enum.uniq()

    for id <- ids,
        n = Enum.find_index(lines, &String.contains?(&1, id)),
        do: "`#{id}` at #{n + 1}"
  end

  defp fit(lines, cap) do
    body = Enum.join(lines, "\n")

    if byte_size(body) <= cap do
      body
    else
      fit_prefix(lines, length(lines), cap, cap, [])
    end
  end

  defp fit_prefix([line | rest], left, cap, free, kept) do
    remaining = free - byte_size(line) - 1

    if remaining >= byte_size(notice(cap, left - 1)) do
      fit_prefix(rest, left - 1, cap, remaining, [line | kept])
    else
      suffix = notice(cap, left)
      if byte_size(suffix) <= free, do: Enum.join(Enum.reverse([suffix | kept]), "\n"), else: ""
    end
  end

  defp notice(cap, left), do: "(pack cut at #{cap} bytes, #{left} lines left out)"

  defp cut(text, max) when byte_size(text) <= max, do: text

  defp cut(text, max),
    do: binary_part(text, 0, max - 3) |> String.chunk(:valid) |> hd() |> Kernel.<>("...")
end
