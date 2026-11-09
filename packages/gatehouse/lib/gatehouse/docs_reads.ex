defmodule Gatehouse.DocsReads do
  @moduledoc """
  How often Claude Code sessions of a repository read its agent docs, per
  file and per section, and how many of those reads took the whole file
  (`verification/FR-1076`). The docs are the files `.gatehouse.exs` names
  under `docs: [paths:]` and `openspec/specs/*/spec.md`; a spec's sections
  stop at requirements, not scenarios. A read is a `Read` call, or a shell
  `cat`, `head` or `sed -n` naming the file. A transcript directory belongs
  to the repository when its name is the repository's escaped path or
  starts with it and a `-`, which is how a session in a worktree or a
  subdirectory is named. It is a report: it writes nothing and never fails.
  """
  @moduledoc tier: :public

  alias Gatehouse.DocRules

  @reader_lines 2000
  @worktree ~r{\A/\.claude/worktrees/[^/]+}

  @type span :: {pos_integer(), pos_integer() | :eof}
  @type read :: %{transcript: String.t(), path: String.t(), spans: [span()]}
  @type section :: %{title: String.t(), first: pos_integer(), last: pos_integer()}

  @doc """
  The report for the repository whose path is `repo` and whose docs are read
  from `checkout`, over the transcripts under `projects` (directories of
  per-project transcript directories), made at or after `since` when given.
  """
  @spec report(Path.t(), Path.t(), [Path.t()], String.t() | nil, pos_integer()) :: String.t()
  def report(repo, checkout, projects, since \\ nil, top \\ 5) do
    docs = Map.new(doc_paths(checkout), &{&1, File.read!(Path.join(checkout, &1))})

    projects
    |> Enum.flat_map(&transcript_dirs(repo, &1))
    |> reads(repo, Map.keys(docs), since)
    |> tally(docs)
    |> render(top)
  end

  @doc "The projects directories: `$CLAUDE_CONFIG_DIR/projects` (default `~/.claude/projects`), then `extra`."
  @spec projects(String.t() | nil, [Path.t()]) :: [Path.t()]
  def projects(config_dir, extra),
    do: Enum.uniq([Path.join(Path.expand(config_dir || "~/.claude"), "projects") | extra])

  # The docs counted under `root`: its `docs: [paths:]` files, then its living specs.
  @spec doc_paths(Path.t()) :: [String.t()]
  defp doc_paths(root) do
    specs =
      root
      |> Path.join("openspec/specs/*/spec.md")
      |> Path.wildcard()
      |> Enum.sort()
      |> Enum.map(&Path.relative_to(&1, root))

    Enum.uniq(DocRules.paths(root) ++ specs)
  end

  # The transcript directories under `projects` that belong to the repository at `repo`.
  @doc false
  @spec transcript_dirs(Path.t(), Path.t()) :: [Path.t()]
  def transcript_dirs(repo, projects) do
    prefix = escape(repo)

    case File.ls(projects) do
      {:ok, names} ->
        for name <- Enum.sort(names),
            name == prefix or String.starts_with?(name, prefix <> "-"),
            do: Path.join(projects, name)

      {:error, _} ->
        []
    end
  end

  # A path as Claude Code names its transcript directory.
  @doc false
  @spec escape(Path.t()) :: String.t()
  def escape(path), do: String.replace(path, ~r/[^A-Za-z0-9-]/, "-")

  # The reads of `docs` in the transcripts under `dirs`, made at or after
  # `since` when given. A session's transcript is `<dir>/<session>.jsonl`
  # and its subagents' `<dir>/<session>/subagents/*.jsonl`; the two
  # depths are named so the listing never walks a whole tree.
  @spec reads([Path.t()], Path.t(), [String.t()], String.t() | nil) :: [read()]
  defp reads(dirs, repo, docs, since) do
    names = docs |> Enum.map(&Path.basename/1) |> Enum.uniq()

    for dir <- dirs,
        glob <- ["*.jsonl", "*/subagents/*.jsonl"],
        file <- Path.wildcard(Path.join(dir, glob)),
        line <- File.stream!(file),
        String.contains?(line, names),
        read <- line_reads(line, file, repo, docs, since),
        do: read
  end

  defp line_reads(line, file, repo, docs, since) do
    with {:ok, %{"message" => %{"content" => content}} = entry} when is_list(content) <-
           JSON.decode(line),
         true <- since == nil or (entry["timestamp"] || "") >= since do
      for %{"type" => "tool_use", "name" => name, "input" => input} <- content,
          {path, spans} <- tool_reads(name, input, repo, docs),
          do: %{transcript: file, path: path, spans: spans}
    else
      _ -> []
    end
  end

  # The docs one tool call reads, as `{path, spans}`.
  @doc false
  @spec tool_reads(String.t(), map(), Path.t(), [String.t()]) :: [{String.t(), [span()]}]
  def tool_reads("Read", %{"file_path" => file_path} = input, repo, docs) do
    case doc(file_path, repo, docs) do
      nil ->
        []

      path ->
        first = positive(input["offset"]) || 1
        [{path, [{first, first + (positive(input["limit"]) || @reader_lines) - 1}]}]
    end
  end

  def tool_reads("Bash", %{"command" => command}, repo, docs) when is_binary(command) do
    command
    |> String.split(~r/&&|\|\||[|\n]|;\s/)
    |> Enum.flat_map(&command_reads(&1, repo, docs))
  end

  def tool_reads(_name, _input, _repo, _docs), do: []

  defp command_reads(segment, repo, docs) do
    words =
      segment
      |> String.split()
      |> Enum.map(&(&1 |> String.trim("'") |> String.trim("\"")))
      |> Enum.drop_while(&(&1 in ["rtk", "proxy", "command"]))

    case words do
      ["cat" | args] ->
        for path <- paths(args, repo, docs), do: {path, [{1, :eof}]}

      ["head" | args] ->
        for path <- paths(args, repo, docs), do: {path, [{1, head_lines(args)}]}

      ["sed", "-n", script | args] ->
        for path <- paths(args, repo, docs), do: {path, sed_spans(script)}

      _ ->
        []
    end
  end

  defp paths(args, repo, docs) do
    for word <- args,
        path = doc(word, repo, docs) || relative(word, docs),
        do: path
  end

  defp relative(word, docs) do
    path = String.replace_prefix(word, "./", "")
    if path in docs, do: path
  end

  defp head_lines(args) do
    case Enum.drop_while(args, &(&1 != "-n")) do
      ["-n", n | _] -> to_lines(Integer.parse(n))
      _ -> Enum.find_value(args, 10, &to_lines(Regex.run(~r/\A-n?(\d+)\z/, &1)))
    end
  end

  defp to_lines({n, ""}), do: n
  defp to_lines([_, n]), do: String.to_integer(n)
  defp to_lines(nil), do: nil
  defp to_lines(_), do: 10

  # The line spans of a `sed -n` script: `A,Bp` and `Np` commands; anything else spans nothing.
  @spec sed_spans(String.t()) :: [span()]
  defp sed_spans(script) do
    for command <- String.split(script, ";"),
        span = sed_span(String.trim(command)),
        span != nil,
        do: span
  end

  defp sed_span(command) do
    case Regex.run(~r/\A(\d+)(?:,(\d+|\$))?p\z/, command) do
      [_, a] -> {String.to_integer(a), String.to_integer(a)}
      [_, a, "$"] -> {String.to_integer(a), :eof}
      [_, a, b] -> {String.to_integer(a), String.to_integer(b)}
      nil -> nil
    end
  end

  defp positive(n) when is_integer(n) and n > 0, do: n
  defp positive(_), do: nil

  # `file_path` relative to `repo` when it is one of `docs` in the checkout or
  # one of its `.claude/worktrees`.
  defp doc(file_path, repo, docs) do
    with true <- String.starts_with?(file_path, repo <> "/"),
         rest = String.replace_prefix(file_path, repo, ""),
         "/" <> path <- String.replace(rest, @worktree, ""),
         true <- path in docs do
      path
    else
      _ -> nil
    end
  end

  # The sections of a markdown text: each heading of at most `depth` `#`s
  # outside code fences, to the line before the next.
  @spec sections(String.t(), pos_integer()) :: [section()]
  defp sections(text, depth) do
    heading = Regex.compile!("\\A\#{1,#{depth}}\\s")
    lines = String.split(text, "\n")

    {heads, _} =
      lines
      |> Enum.with_index(1)
      |> Enum.reduce({[], false}, fn {line, n}, {heads, fenced?} ->
        cond do
          String.starts_with?(String.trim_leading(line), "```") -> {heads, not fenced?}
          not fenced? and Regex.match?(heading, line) -> {[{String.trim(line), n} | heads], false}
          true -> {heads, fenced?}
        end
      end)

    heads = Enum.reverse(heads)
    heads = if match?([{_, 1} | _], heads), do: heads, else: [{"(top)", 1} | heads]

    heads
    |> Enum.zip(Enum.drop(heads, 1) ++ [{nil, length(lines) + 1}])
    |> Enum.map(fn {{title, first}, {_, next}} ->
      %{title: title, first: first, last: next - 1}
    end)
  end

  # Per doc: its bytes, its reads, the whole-file reads among them, the reads
  # of each section and the bytes the reads covered; and the transcripts that
  # read any doc.
  @doc false
  @spec tally([read()], %{String.t() => String.t()}) :: map()
  def tally(reads, docs) do
    files =
      Map.new(docs, fn {path, text} ->
        lines = String.split(text, "\n")
        count = length(lines)
        own = Enum.filter(reads, &(&1.path == path))
        spans = Enum.map(own, fn read -> Enum.map(read.spans, &clamp(&1, count)) end)

        read_sections =
          for s <- sections(text, depth(path)),
              n = Enum.count(spans, fn read -> Enum.any?(read, &overlaps?(&1, s)) end),
              n > 0,
              do: {s.title, n}

        {path,
         %{
           bytes: byte_size(text),
           reads: length(own),
           whole: Enum.count(spans, &({1, count} in &1)),
           read_bytes: spans |> List.flatten() |> Enum.map(&span_bytes(lines, &1)) |> Enum.sum(),
           sections: read_sections
         }}
      end)

    transcripts =
      reads |> Enum.filter(&Map.has_key?(docs, &1.path)) |> Enum.uniq_by(& &1.transcript)

    %{files: files, transcripts: length(transcripts)}
  end

  defp depth(path), do: if(String.starts_with?(path, "openspec/specs/"), do: 3, else: 6)

  defp clamp({first, :eof}, count), do: {first, count}
  defp clamp({first, last}, count), do: {first, min(last, count)}

  defp overlaps?({a, b}, s), do: a <= s.last and b >= s.first

  defp span_bytes(lines, {first, last}) do
    lines
    |> Enum.slice((first - 1)..(last - 1)//1)
    |> Enum.map(&(byte_size(&1) + 1))
    |> Enum.sum()
  end

  # The tally as a table, the `top` most-read sections under each file.
  @spec render(map(), pos_integer()) :: String.t()
  defp render(%{files: files, transcripts: transcripts}, top) do
    rows =
      files
      |> Enum.sort_by(fn {path, f} -> {-f.reads, path} end)
      |> Enum.map(fn {path, f} ->
        head =
          "#{path}  bytes #{f.bytes}  reads #{f.reads}  whole #{f.whole}  read-bytes #{f.read_bytes}"

        sections =
          f.sections
          |> Enum.sort_by(fn {title, n} -> {-n, title} end)
          |> Enum.take(top)
          |> Enum.map(fn {title, n} -> "    #{n}  #{title}" end)

        Enum.join([head | sections], "\n")
      end)

    total = files |> Map.values() |> Enum.map(& &1.read_bytes) |> Enum.sum()
    per = if transcripts > 0, do: div(total, transcripts), else: 0

    Enum.join(rows, "\n") <>
      "\n#{transcripts} transcripts read an agent doc; #{per} bytes read per transcript (current text)"
  end
end
