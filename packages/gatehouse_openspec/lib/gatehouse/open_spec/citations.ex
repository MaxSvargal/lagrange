defmodule Gatehouse.OpenSpec.Citations do
  @moduledoc """
  A proposal's citations resolve (`verification/FR-1018`): in each change
  created on or after the day `learn-from-each-incident` was archived,
  every backticked `path:line` of `proposal.md` and `design.md` names a
  path found as written, or by a basename or path ending only one tracked
  file has, and a line inside it. A `repo@sha:path:line` citation is not
  resolved. A Why cites a file, another repository, or the design's `## Evidence`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Metadata, Tree}

  @citation ~r/`((?:[\w.\/-]+\.[A-Za-z]\w*|(?:[\w.-]+\/)+[\w-]+)):(\d+)(?:-(\d+))?`(?: to `:(\d+)`)?/
  @remote ~r/`[\w.-]+@[0-9a-f]{7,40}:[^`\s]+:\d+/

  @impl true
  def findings(root), do: findings(root, [])

  @doc false
  @spec findings(Path.t(), keyword()) :: [Finding.t()]
  def findings(root, opts) do
    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))

    case Keyword.get_lazy(opts, :since, fn -> since(tree) end) do
      nil ->
        []

      since ->
        files = tracked(root)

        for change <- tree.changes,
            covered?(change, since),
            finding <- judge(root, change, files),
            do: finding
    end
  end

  @doc false
  def since(tree, origin \\ "learn-from-each-incident") do
    archived = ~r"/archive/(\d{4}-\d{2}-\d{2})-#{Regex.escape(origin)}/"

    Enum.find_value(tree.archived_deltas, fn {_cap, path, _text} ->
      case Regex.run(archived, path) do
        [_, day] -> Date.from_iso8601!(day)
        nil -> nil
      end
    end)
  end

  @doc false
  def covered?(change, since) do
    case Date.from_iso8601(to_string(Metadata.text(change.metadata, "created"))) do
      {:ok, day} -> Date.compare(day, since) != :lt
      _ -> false
    end
  end

  defp judge(root, change, files) do
    proposal = read(root, change.dir, "proposal.md")
    design = read(root, change.dir, "design.md")

    cited =
      for {name, text} <- [{"proposal.md", proposal}, {"design.md", design}],
          [cite, path | lines] <- Regex.scan(@citation, text),
          message <- [resolve(root, files, path, lines)],
          message != nil,
          do: fail(change, name, "#{cite}: #{message}")

    cited ++ why(change, proposal, design)
  end

  defp resolve(root, files, path, lines) do
    case locate(root, files, path) do
      {:ok, file} ->
        length = lines(Path.join(root, file))
        last = lines |> Enum.reject(&(&1 == "")) |> Enum.map(&String.to_integer/1) |> Enum.max()
        if last > length, do: "#{file} has #{length} lines"

      {:error, message} ->
        message
    end
  end

  defp locate(root, files, path) do
    if path =~ "/" and File.regular?(Path.join(root, path)) do
      {:ok, path}
    else
      case Enum.filter(files, &(&1 == path or String.ends_with?(&1, "/" <> path))) do
        [file] -> {:ok, file}
        [] -> {:error, "no file `#{path}`"}
        many -> {:error, ambiguous(many, path)}
      end
    end
  end

  # A bare root name stays ambiguous (`verification/FR-1018/S2`): it is as
  # often a copy in another repository. The hint names the form that
  # resolves to this repository's root file.
  defp ambiguous(files, path) do
    hint = if path in files, do: " (`./#{path}` for the root one)", else: ""
    "#{length(files)} files end in `#{path}`; give a longer path" <> hint
  end

  defp lines(path) do
    text = File.read!(path)
    count = length(String.split(text, "\n"))
    if String.ends_with?(text, "\n"), do: count - 1, else: count
  end

  defp why(change, proposal, design) do
    body =
      case Regex.run(~r/^## Why\s*\n(.*?)(?=^## |\z)/ms, proposal) do
        [_, body] -> body
        nil -> ""
      end

    cites? = Regex.match?(@citation, body) or Regex.match?(@remote, body)
    evidence? = body =~ "Evidence" and Regex.match?(~r/^## Evidence\b/m, design)

    if cites? or evidence?,
      do: [],
      else: [fail(change, "proposal.md", "the Why cites no file, repository or `## Evidence`")]
  end

  defp read(root, dir, name) do
    case File.read(Path.join([root, dir, name])) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  @doc false
  @spec remap(Path.t()) :: [{Path.t(), String.t(), [String.t()]}]
  def remap(root) do
    with {:ok, cached} <- git(root, ~w(ls-files --cached)),
         {:ok, status} <- git(root, ~w(status --porcelain --untracked-files=all)) do
      cached = MapSet.new(String.split(cached, "\n", trim: true))
      dirty = MapSet.new(String.split(status, "\n", trim: true), &String.slice(&1, 3..-1//1))
      files = tracked(root)

      for change <- Tree.load(root, Gatehouse.OpenSpec.settings(root)).changes,
          doc <- [Path.join(change.dir, "proposal.md"), Path.join(change.dir, "design.md")],
          File.regular?(Path.join(root, doc)),
          do: remap_doc(root, doc, files, cached, dirty)
    else
      _ -> []
    end
  end

  defp remap_doc(root, doc, files, cached, dirty) do
    text = File.read!(Path.join(root, doc))

    with false <- doc in dirty,
         {:ok, base} when base != "" <- git(root, ["log", "-1", "--format=%H", "--", doc]),
         {:ok, changed} <- git(root, ["diff", "--no-renames", "--name-status", base]) do
      changed =
        for line <- String.split(changed, "\n", trim: true),
            [status, file] = String.split(line, "\t", parts: 2),
            into: %{},
            do: {file, status}

      cited =
        for [cite, path | lines] <- Enum.uniq(Regex.scan(@citation, text)),
            do: {cite, remap_cite(root, files, {base, cached, changed}, path, lines)}

      shifted = Map.new(for {cite, {:shift, to}} <- cited, do: {cite, to})
      notes = for {cite, result} <- cited, note = note(cite, result), do: "#{doc}: #{note}"
      {doc, Regex.replace(@citation, text, &Map.get(shifted, &1, &1)), notes}
    else
      _ -> {doc, text, ["#{doc}: left: it has uncommitted edits"]}
    end
  end

  defp remap_cite(root, files, {base, cached, changed}, path, lines) do
    numbers = lines |> Enum.reject(&(&1 == "")) |> Enum.map(&String.to_integer/1)
    span = {hd(numbers), Enum.max(numbers)}

    with {:ok, file} <- locate(root, files, path),
         file = String.replace_prefix(file, "./", ""),
         {:now, true} <- {:now, File.regular?(Path.join(root, file))},
         status = changed[file],
         {:base, true} <- {:base, status != "A" and (status != nil or file in cached)},
         {:ok, diff} <- diff(root, base, file, status) do
      hunks =
        for [_, a, b, d] <- Regex.scan(~r/^@@ -(\d+)(,\d+|) \+\d+(,\d+|) @@/m, diff),
            do: hunk(a, b, d)

      if Enum.all?(hunks, &(before?(&1, span) or after?(&1, span))) do
        delta =
          for {_, old, new} = h <- hunks,
              before?(h, span),
              reduce: 0,
              do: (acc -> acc + new - old)

        {:shift, shifted(path, lines, delta)}
      else
        :reader
      end
    else
      {:error, message} -> {:left, message}
      {:now, false} -> {:left, "#{path} is missing"}
      {:base, _} -> {:left, "#{path} is missing at #{String.slice(base, 0, 12)}"}
      :error -> {:left, "git diff failed"}
    end
  end

  defp diff(_root, _base, _file, nil), do: {:ok, ""}
  defp diff(root, base, file, _status), do: git(root, ["diff", "-U0", base, "--", file])

  defp hunk(start, old, new), do: {String.to_integer(start), count(old), count(new)}

  defp count(""), do: 1
  defp count("," <> n), do: String.to_integer(n)

  # A hunk of no old lines inserts after its start line.
  defp before?({start, 0, _}, {first, _}), do: start < first
  defp before?({start, old, _}, {first, _}), do: start + old - 1 < first

  defp after?({start, 0, _}, {_, last}), do: start >= last
  defp after?({start, _, _}, {_, last}), do: start > last

  defp shifted(path, [first | rest], delta) do
    at = fn n -> Integer.to_string(String.to_integer(n) + delta) end

    case rest do
      [] -> "`#{path}:#{at.(first)}`"
      [last] -> "`#{path}:#{at.(first)}-#{at.(last)}`"
      ["", to] -> "`#{path}:#{at.(first)}` to `:#{at.(to)}`"
      [last, to] -> "`#{path}:#{at.(first)}-#{at.(last)}` to `:#{at.(to)}`"
    end
  end

  defp note(cite, {:shift, cite}), do: nil
  defp note(cite, {:shift, to}), do: "#{cite} is now #{to}"
  defp note(cite, :reader), do: "#{cite} needs a reader: its lines changed since the document"
  defp note(cite, {:left, message}), do: "#{cite} left: #{message}"

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim_trailing(out)}
      _ -> :error
    end
  end

  defp tracked(root) do
    case System.cmd("git", ~w(ls-files --cached --others --exclude-standard),
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end

  defp fail(change, name, message),
    do: %Finding{
      rule: "citations",
      file: Path.join(change.dir, name),
      message: "#{change.id}: #{message}"
    }
end
