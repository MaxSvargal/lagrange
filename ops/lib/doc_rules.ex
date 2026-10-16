if !Code.ensure_loaded?(Ops.Gates), do: Code.require_file("gates.ex", __DIR__)

defmodule Ops.DocRules do
  @moduledoc """
  Every rule paragraph in `CLAUDE.md` and `docs/agents/*.md` ends with
  `(check: <ref>)` or `(unenforced)`, each `<ref>` resolves to a gate step
  or a tracked file, and the `(unenforced)` count stays at or under
  `docs/agents/unenforced-rules.ceiling` (`verification/FR-048`). The rule
  count equals `docs/agents/rules.count` and each doc stays at or under its
  row in `docs/agents/bytes.ceiling` (`verification/FR-056`).

  A rule paragraph is a paragraph or list item outside code fences, tables
  and generated regions whose text says must, never, always, do not or
  SHALL. Loaded by root `mix.exs` with `Code.require_file/2`.
  """

  @root Path.expand("../..", __DIR__)
  @ceiling_path "docs/agents/unenforced-rules.ceiling"
  @count_path "docs/agents/rules.count"
  @bytes_path "docs/agents/bytes.ceiling"
  @rule ~r/\b(?:must|never|always|do not|don't|shall)\b/i
  @citation ~r/\((?:check: (?<refs>[^()]+)|(?<unenforced>unenforced))\)\s*\z/
  @item ~r/\A\s*(?:[-*+]|\d+\.)\s/
  @region_start ~r/\A\s*<!-- (?:gates|ash-derived):start/
  @region_end ~r/\A\s*<!-- (?:gates|ash-derived):end/

  @type block :: %{line: pos_integer(), last: pos_integer(), text: String.t()}
  @type problem ::
          {:uncited, String.t(), pos_integer()}
          | {:dangling, String.t(), pos_integer(), String.t()}

  @doc "The docs this check reads, relative to the repository root."
  @spec paths(Path.t()) :: [String.t()]
  def paths(root \\ @root) do
    agents = root |> Path.join("docs/agents/*.md") |> Path.wildcard() |> Enum.sort()
    ["CLAUDE.md" | Enum.map(agents, &Path.relative_to(&1, root))]
  end

  @doc "The paragraphs and list items of a markdown text, each with its first and last line."
  @spec blocks(String.t()) :: [block()]
  def blocks(text) do
    {blocks, current, _mode} =
      text
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.reduce({[], nil, :text}, &step/2)

    Enum.reverse(close(blocks, current))
  end

  defp step({line, _n}, {blocks, current, :fence}) do
    if fence?(line), do: {blocks, current, :text}, else: {blocks, current, :fence}
  end

  defp step({line, _n}, {blocks, current, :region}) do
    if Regex.match?(@region_end, line),
      do: {blocks, current, :text},
      else: {blocks, current, :region}
  end

  defp step({line, n}, {blocks, current, :text}) do
    trimmed = String.trim(line)

    cond do
      fence?(line) ->
        {close(blocks, current), nil, :fence}

      Regex.match?(@region_start, line) ->
        {close(blocks, current), nil, :region}

      trimmed == "" or String.starts_with?(trimmed, ["#", "|", "<!--"]) ->
        {close(blocks, current), nil, :text}

      Regex.match?(@item, line) or current == nil ->
        {close(blocks, current), %{line: n, last: n, text: trimmed}, :text}

      true ->
        {blocks, %{current | last: n, text: current.text <> " " <> trimmed}, :text}
    end
  end

  defp fence?(line), do: line |> String.trim_leading() |> String.starts_with?("```")

  defp close(blocks, nil), do: blocks
  defp close(blocks, block), do: [block | blocks]

  @doc "The blocks of `text` that state a rule."
  @spec rules(String.t()) :: [block()]
  def rules(text), do: Enum.filter(blocks(text), &Regex.match?(@rule, &1.text))

  @doc "A block's citation: `{:check, refs}`, `:unenforced`, or `nil` for none."
  @spec citation(String.t()) :: {:check, [String.t()]} | :unenforced | nil
  def citation(text) do
    case Regex.named_captures(@citation, text) do
      %{"unenforced" => "unenforced"} ->
        :unenforced

      %{"refs" => refs} when refs != "" ->
        {:check, refs |> String.split(",") |> Enum.map(&String.trim/1)}

      _ ->
        nil
    end
  end

  @doc """
  The problems and `(unenforced)` count of `docs`, `[{path, text}]`.
  `known?` answers whether a citation's ref names a gate step or a tracked file.
  """
  @spec findings([{String.t(), String.t()}], (String.t() -> boolean())) ::
          {[problem()], non_neg_integer()}
  def findings(docs, known?) do
    cited =
      for {path, text} <- docs, block <- rules(text), do: {path, block, citation(block.text)}

    problems =
      Enum.flat_map(cited, fn
        {path, block, nil} ->
          [{:uncited, path, block.line}]

        {path, block, {:check, refs}} ->
          for ref <- refs, not known?.(ref), do: {:dangling, path, block.line, ref}

        {_path, _block, :unenforced} ->
          []
      end)

    {problems, Enum.count(cited, &match?({_, _, :unenforced}, &1))}
  end

  @doc """
  `:ok`, or `{:error, lines}` naming each uncited rule, each dangling citation
  and a count over `ceiling`.
  """
  @spec check([{String.t(), String.t()}], (String.t() -> boolean()), non_neg_integer()) ::
          :ok | {:error, [String.t()]}
  def check(docs, known?, ceiling) do
    {problems, count} = findings(docs, known?)

    lines =
      Enum.map(problems, fn
        {:uncited, path, line} ->
          "#{path}:#{line}: a rule with neither `(check: <step or path>)` nor `(unenforced)`"

        {:dangling, path, line, ref} ->
          "#{path}:#{line}: `(check: #{ref})` names no gate step and no tracked file"
      end) ++
        if count > ceiling,
          do: [
            "#{count} `(unenforced)` rules, over the #{ceiling} that #{@ceiling_path} allows"
          ],
          else: []

    if lines == [], do: :ok, else: {:error, lines}
  end

  @doc "The ceiling held in `text`: the first line that is not a `#` comment."
  @spec read_ceiling(String.t()) :: non_neg_integer()
  def read_ceiling(text) do
    text
    |> String.split("\n")
    |> Enum.reject(&(String.starts_with?(&1, "#") or String.trim(&1) == ""))
    |> hd()
    |> String.trim()
    |> String.to_integer()
  end

  @doc "`text` with its ceiling lowered to `count`; a count above it leaves it unchanged."
  @spec lower_ceiling(String.t(), non_neg_integer()) :: String.t()
  def lower_ceiling(text, count) do
    ceiling = read_ceiling(text)

    if count < ceiling,
      do: String.replace(text, ~r/^#{ceiling}$/m, Integer.to_string(count), global: false),
      else: text
  end

  @doc "The number of rule blocks in `docs`."
  @spec rule_count([{String.t(), String.t()}]) :: non_neg_integer()
  def rule_count(docs),
    do: docs |> Enum.map(fn {_, text} -> length(rules(text)) end) |> Enum.sum()

  @doc """
  The lines naming each guard `docs` break: a rule count other than
  `recorded`, a doc with no row in `ceilings` (`%{path => bytes}`), and a
  doc larger than its row.
  """
  @spec guard([{String.t(), String.t()}], non_neg_integer(), %{String.t() => non_neg_integer()}) ::
          [String.t()]
  def guard(docs, recorded, ceilings) do
    counted = rule_count(docs)

    count =
      if counted == recorded,
        do: [],
        else: [
          "#{counted} rules counted, #{recorded} recorded in #{@count_path}: restore the rule, or set the count to #{counted} in the same commit when the change means it"
        ]

    bytes =
      for {path, text} <- docs,
          size = byte_size(text),
          line = byte_problem(path, size, Map.get(ceilings, path)),
          line != nil,
          do: line

    count ++ bytes
  end

  defp byte_problem(path, size, nil),
    do: "#{path}: #{size} bytes and no row in #{@bytes_path}; add the row `#{path} #{size}`"

  defp byte_problem(path, size, ceiling) when size > ceiling,
    do: "#{path}: #{size} bytes, over its ceiling of #{ceiling} in #{@bytes_path}; shorten it"

  defp byte_problem(_path, _size, _ceiling), do: nil

  @doc "The number `text` holds, as `read_ceiling/1` reads it."
  def read_count(text), do: read_ceiling(text)

  @doc "The rows of a bytes ceiling as `%{path => bytes}`."
  @spec read_bytes(String.t()) :: %{String.t() => non_neg_integer()}
  def read_bytes(text) do
    for line <- String.split(text, "\n"),
        line = String.trim(line),
        line != "" and not String.starts_with?(line, "#"),
        [path, bytes] = String.split(line),
        into: %{},
        do: {path, String.to_integer(bytes)}
  end

  @doc """
  `text` with each row lowered to its file's size in `sizes` and the rows
  of files not in `sizes` dropped; a row is never raised and never added.
  """
  @spec lower_bytes(String.t(), %{String.t() => non_neg_integer()}) :: String.t()
  def lower_bytes(text, sizes) do
    text
    |> String.split("\n")
    |> Enum.flat_map(fn line ->
      case String.split(line) do
        [path, bytes] when binary_part(path, 0, 1) != "#" ->
          lower_row(line, path, String.to_integer(bytes), Map.fetch(sizes, path))

        _ ->
          [line]
      end
    end)
    |> Enum.join("\n")
  end

  defp lower_row(_line, _path, _bytes, :error), do: []
  defp lower_row(_line, path, bytes, {:ok, size}) when size < bytes, do: ["#{path} #{size}"]
  defp lower_row(line, _path, _bytes, {:ok, _size}), do: [line]

  @doc """
  `mix docs.rules`: checks the docs against the gate steps, the tracked
  files, the rule count and the byte ceilings. `--write` lowers the
  `(unenforced)` ceiling to the count and each byte row to its file's size;
  it never raises either.
  """
  def main(argv) do
    Mix.Task.run("compile")
    docs = docs()
    known? = repo_known()
    ceiling_file = Path.join(@root, @ceiling_path)
    bytes_file = Path.join(@root, @bytes_path)
    {_problems, count} = findings(docs, known?)

    if "--write" in argv do
      File.write!(ceiling_file, lower_ceiling(File.read!(ceiling_file), count))
      sizes = Map.new(docs, fn {path, text} -> {path, byte_size(text)} end)
      File.write!(bytes_file, lower_bytes(File.read!(bytes_file), sizes))
    end

    ceiling = ceiling_file |> File.read!() |> read_ceiling()
    recorded = @root |> Path.join(@count_path) |> File.read!() |> read_count()
    guarded = guard(docs, recorded, bytes_file |> File.read!() |> read_bytes())

    case check(docs, known?, ceiling) do
      :ok when guarded != [] ->
        Mix.raise("""
        docs.rules:
        #{Enum.map_join(guarded, "\n", &"  #{&1}")}
        Fix: each line above names its fix; a byte ceiling falls with `mix docs.rules --write` and rises only with a `Ratchet-Raise:` trailer
        """)

      :ok when count < ceiling ->
        Mix.raise("""
        docs.rules: #{count} `(unenforced)` rules, under the #{ceiling} in #{@ceiling_path}
        Fix: run `mix docs.rules --write` to lower the ceiling to #{count}
        """)

      :ok ->
        Mix.shell().info(
          "docs.rules: every rule names its check; #{recorded} rules, #{count} unenforced (ceiling #{ceiling})"
        )

      {:error, lines} ->
        Mix.raise("""
        docs.rules:
        #{Enum.map_join(lines ++ guarded, "\n", &"  #{&1}")}
        Fix: end each rule above with `(check: <gate step or tracked path>)`, or `(unenforced)` while #{@ceiling_path} allows it; never raise the ceiling
        """)
    end
  end

  @doc """
  Whether `ref` is in `steps` or `tracked`; a `path:line` counts as its path,
  and a directory counts when it holds a tracked file.
  """
  @spec known(MapSet.t(), MapSet.t()) :: (String.t() -> boolean())
  def known(steps, tracked) do
    fn ref ->
      path = String.replace(ref, ~r/(:\d+)+\z/, "")
      MapSet.member?(steps, ref) or MapSet.member?(tracked, path)
    end
  end

  @doc "The docs this check reads, as `[{path, text}]`."
  def docs(root \\ @root),
    do: for(path <- paths(root), do: {path, File.read!(Path.join(root, path))})

  @doc "`known/2` over this repository's gate steps and tracked files."
  def repo_known, do: known(gate_steps(), tracked())

  @doc "The ceiling `#{@ceiling_path}` holds."
  def ceiling, do: @root |> Path.join(@ceiling_path) |> File.read!() |> read_ceiling()

  @doc "The rule count `#{@count_path}` records."
  def recorded_count, do: @root |> Path.join(@count_path) |> File.read!() |> read_count()

  @doc "The rows `#{@bytes_path}` holds."
  def byte_ceilings, do: @root |> Path.join(@bytes_path) |> File.read!() |> read_bytes()

  defp gate_steps do
    for {_gate, steps} <- Ops.Gates.lists(),
        step <- steps,
        into: MapSet.new(["docs.rules"]),
        do: step.name
  end

  defp tracked do
    {out, 0} = System.cmd("git", ["ls-files"], cd: @root)
    files = String.split(out, "\n", trim: true)
    MapSet.new(files ++ Enum.flat_map(files, &parents/1))
  end

  defp parents(path) do
    path
    |> Path.dirname()
    |> Stream.iterate(&Path.dirname/1)
    |> Enum.take_while(&(&1 != "."))
  end
end
