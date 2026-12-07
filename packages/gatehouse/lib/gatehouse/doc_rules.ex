defmodule Gatehouse.DocRules do
  @moduledoc """
  Every rule paragraph in the agent docs ends with `(check: <ref>)` or
  `(unenforced)`, and each `<ref>` resolves to a gate step, a name under
  `known:` or a tracked file (`verification/FR-048`). The `(unenforced)`
  count against its ceiling and a doc over its byte row are reported to
  the diff that touched them, never failed (`testing/FR-059`), except a
  hot doc's (`Gatehouse.DocRules.Limits`); a byte row naming no doc fails
  (`testing/FR-303`), and so does a committed `gates:start` or
  `codemap:start` marker, since those tables are printed by `mix
  gatehouse.brief`, not committed (`testing/FR-1039`). A rule paragraph is
  a paragraph or list item outside code fences, tables and generated
  regions whose text outside code spans says must, never, always, do not
  or SHALL.
  """

  alias Gatehouse.{Bookkeeping, Config, Touched}
  alias Gatehouse.DocRules.Limits

  @settings [
    paths: ["AGENTS.md", "CLAUDE.md"],
    count: nil,
    bytes: nil,
    unenforced: nil,
    hot: [],
    cold: [],
    known: [],
    forbidden: [],
    rule_words: nil,
    links: nil
  ]
  @rule ~r/\b(?:must|never|always|do not|don't|shall)\b/i
  @citation ~r/\((?:check: (?<refs>[^()]+)|(?<unenforced>unenforced))\)\s*\z/
  @code_span ~r/(`+).+?\1/
  @item ~r/\A\s*(?:[-*+]|\d+\.)\s/
  @region_start ~r/\A\s*<!-- (?:gates|ash-derived|dsl):start/
  @region_end ~r/\A\s*<!-- (?:gates|ash-derived|dsl):end/
  @generated ~r/<!-- (gates|codemap):start -->/

  @type block :: %{line: pos_integer(), last: pos_integer(), text: String.t()}
  @type problem ::
          {:uncited, String.t(), pos_integer()}
          | {:dangling, String.t(), pos_integer(), String.t()}

  @doc """
  The `docs:` section of the project at `root`, with its defaults.

  The `docs:` section of `.gatehouse.exs`: `paths:` (globs of the docs),
  `bytes:` and `unenforced:` (the files holding the byte rows and the
  `(unenforced)` ceiling; each optional; `count:` is accepted and read by
  nothing), `hot:` and `cold:` (globs of the docs whose overrun fails a
  touching diff, and of the docs with no byte row),
  `known:` (refs that count as checks beside the gate steps) and
  `forbidden:` (`{glob, pattern, why}`: a line under `glob` matching the
  regex `pattern` fails, naming the file and line), `rule_words:` (the
  words that make a paragraph a rule, as a regex alternation such as
  `"verboten|interdit"` matched as whole words, case-insensitive and
  Unicode-aware, or a `Regex`; unset, the English words above;
  `verification/FR-1001`) and `links:` (the globs `Gatehouse.DocLinks` reads). Docs that hold no rule
  paragraph are reported, read 0 rule paragraphs (`verification/FR-1001`).
  """
  def settings(root \\ Config.root()),
    do: :docs |> Config.section(root) |> Keyword.validate!(@settings)

  @doc "The docs this check reads, relative to `root`, in the order `paths:` lists them."
  @spec paths(Path.t()) :: [String.t()]
  def paths(root \\ Config.root()) do
    root
    |> settings()
    |> Keyword.fetch!(:paths)
    |> Enum.flat_map(fn glob ->
      root
      |> Path.join(glob)
      |> Path.wildcard()
      |> Enum.sort()
      |> Enum.map(&Path.relative_to(&1, root))
    end)
    |> Enum.uniq()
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
  def rules(text), do: rules(text, @rule)

  defp rules(text, pattern),
    do: Enum.filter(blocks(text), &Regex.match?(pattern, prose(&1.text)))

  # ⚠️ A rule word inside a code span names a thing (a skill, a flag), so it does not make
  # the paragraph a rule; the rest of the line still can.
  defp prose(text), do: String.replace(text, @code_span, " ")

  @doc false
  @spec rule_pattern(String.t() | Regex.t() | nil) :: Regex.t()
  def rule_pattern(nil), do: @rule
  def rule_pattern(%Regex{} = pattern), do: pattern
  def rule_pattern(words) when is_binary(words), do: Regex.compile!("\\b(?:#{words})\\b", "iu")

  @doc false
  def rule_pattern_of(root), do: rule_pattern(settings(root)[:rule_words])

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
  @spec findings([{String.t(), String.t()}], (String.t() -> boolean()), Regex.t()) ::
          {[problem()], non_neg_integer()}
  def findings(docs, known?, pattern \\ @rule) do
    cited =
      for {path, text} <- docs,
          block <- rules(text, pattern),
          do: {path, block, citation(block.text)}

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
  `:ok`, or `{:error, lines}` naming each uncited rule and each dangling
  citation.
  """
  @spec check([{String.t(), String.t()}], (String.t() -> boolean())) ::
          :ok | {:error, [String.t()]}
  def check(docs, known?), do: docs |> findings(known?) |> elem(0) |> problem_lines()

  defp problem_lines(problems) do
    lines =
      Enum.map(problems, fn
        {:uncited, path, line} ->
          "#{path}:#{line}: a rule with neither `(check: <step or path>)` nor `(unenforced)`"

        {:dangling, path, line, ref} ->
          "#{path}:#{line}: `(check: #{ref})` names no gate step and no tracked file"
      end)

    if lines == [], do: :ok, else: {:error, lines}
  end

  @doc "The lines naming each line of a `forbidden:` glob's files that matches its pattern."
  @spec forbidden(Path.t()) :: [String.t()]
  def forbidden(root \\ Config.root()) do
    for {glob, pattern, why} <- settings(root)[:forbidden],
        file <- root |> Path.join(glob) |> Path.wildcard() |> Enum.sort(),
        {line, n} <- file |> File.read!() |> String.split("\n") |> Enum.with_index(1),
        Regex.match?(Regex.compile!(pattern), line),
        do: "#{Path.relative_to(file, root)}:#{n}: #{why}"
  end

  @doc "The line naming a `(unenforced)` count over `ceiling`, else `nil`; reported, never failing."
  @spec ceiling_note(non_neg_integer(), non_neg_integer(), String.t()) :: String.t() | nil
  def ceiling_note(count, ceiling, path \\ "the ceiling")

  def ceiling_note(count, ceiling, path) when count > ceiling,
    do: "#{count} `(unenforced)` rules, over the #{ceiling} that #{path} allows"

  def ceiling_note(_count, _ceiling, _path), do: nil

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

  defp rule_count(docs, pattern),
    do: docs |> Enum.map(fn {_, text} -> length(rules(text, pattern)) end) |> Enum.sum()

  # The lines naming each committed generated-table marker in `docs`; the
  # tables are printed by `mix gatehouse.brief --gates` and `--codemap`
  # (`testing/FR-1039`).
  @doc false
  @spec markers([{String.t(), String.t()}]) :: [String.t()]
  def markers(docs) do
    for {path, text} <- docs,
        {line, n} <- text |> String.split("\n") |> Enum.with_index(1),
        [_, name] <- [Regex.run(@generated, line)],
        do:
          "#{path}:#{n}: holds the generated `#{name}:start` marker; the table is not committed, " <>
            "`mix gatehouse.brief --#{if name == "gates", do: "gates", else: "codemap"}` prints it"
  end

  @doc "The rows of a bytes ceiling as `%{path => bytes}`."
  @spec read_bytes(String.t()) :: %{String.t() => non_neg_integer()}
  def read_bytes(text) do
    for {_n, %{key: path, values: [bytes]}} <- Bookkeeping.numbered(:bytes, text),
        into: %{},
        do: {path, String.to_integer(bytes)}
  end

  @doc """
  `text` with each row more than two `band`s above its file's size in
  `sizes` (a glob row: the sum of the files it matches) lowered to the size
  plus one band, and the rows measuring no file of `sizes` dropped; a row
  is never raised and never added (`verification/FR-1090`).
  """
  @spec lower_bytes(String.t(), %{String.t() => non_neg_integer()}, Bookkeeping.band() | 0) ::
          String.t()
  def lower_bytes(text, sizes, band \\ 0), do: Limits.lower(text, sizes, band)

  @doc """
  `mix gatehouse.doc_rules`: checks the docs against the gate steps, the
  tracked files and the byte rows, and refuses a committed generated
  table. `--write` lowers the `(unenforced)` ceiling to the count and each
  byte row past two bands of its kind; it never raises either.
  """
  def main(argv, root \\ Config.root()) do
    settings = settings(root)
    docs = docs(root)
    known? = repo_known(root)
    pattern = rule_pattern(settings[:rule_words])
    {problems, count} = findings(docs, known?, pattern)
    file = fn key -> settings[key] && Path.join(root, settings[key]) end
    warm = Limits.warm(docs, settings[:cold])
    touched = Touched.files(root)

    if "--write" in argv,
      do: lower(warm, count, file.(:unenforced), file.(:bytes), band(settings[:bytes], root))

    ceiling = if unenforced = file.(:unenforced), do: unenforced |> File.read!() |> read_ceiling()

    limits = limits(warm, file.(:bytes), settings, touched)

    notes =
      limits.notes ++
        unenforced_notes(docs, touched, count, ceiling, settings) ++ read_none(docs, pattern)

    for note <- notes, do: Mix.shell().info([:yellow, "reported: doc_rules: #{note}"])

    refused =
      forbidden(root) ++ stale_bytes(warm, file.(:bytes)) ++ markers(docs) ++ limits.failures

    case forbid(problem_lines(problems), refused) do
      :ok ->
        Mix.shell().info(
          "doc_rules: every rule names its check; #{count} unenforced" <>
            if(ceiling, do: " (ceiling #{ceiling})", else: "")
        )

        Gatehouse.Gates.reported(notes)

      {:error, lines} ->
        Mix.raise("""
        doc_rules:
        #{Enum.map_join(lines, "\n", &"  #{&1}")}
        Fix: end each rule above with `(check: <gate step or tracked path>)` or `(unenforced)`; for any other line, do what it says
        """)
    end
  end

  defp band(nil, _root), do: 0

  defp band(bytes, root),
    do: Bookkeeping.band(Bookkeeping.ratchet(bytes, Bookkeeping.settings(root)))

  defp unenforced_notes(docs, touched, count, ceiling, settings) do
    if Touched.any?(touched, Enum.map(docs, &elem(&1, 0))),
      do: ceiling_notes(count, ceiling, settings[:unenforced]),
      else: []
  end

  defp limits(_warm, nil, _settings, _touched), do: %{notes: [], failures: []}

  defp limits(warm, bytes, settings, touched),
    do:
      Limits.check(warm, bytes |> File.read!() |> read_bytes(), settings[:bytes],
        touched: touched,
        hot: settings[:hot]
      )

  defp read_none(docs, pattern) do
    if rule_count(docs, pattern) == 0,
      do: ["read 0 rule paragraphs in #{length(docs)} docs (`docs: [paths:]`)"],
      else: []
  end

  defp lower(docs, count, unenforced, bytes, band) do
    if unenforced, do: File.write!(unenforced, lower_ceiling(File.read!(unenforced), count))

    if bytes do
      sizes = Map.new(docs, fn {path, text} -> {path, byte_size(text)} end)
      File.write!(bytes, lower_bytes(File.read!(bytes), sizes, band))
    end
  end

  defp stale_bytes(_docs, nil), do: []

  defp stale_bytes(docs, path) do
    paths = Enum.map(docs, &elem(&1, 0))
    {rows, _text} = Bookkeeping.stale(:bytes, File.read!(path), &Limits.held?(&1, paths))

    for row <- rows,
        do:
          "#{Path.basename(path)}: #{row.key} is no doc this check reads; `mix gatehouse.doc_rules --write` drops the row"
  end

  defp forbid(:ok, []), do: :ok
  defp forbid(:ok, lines), do: {:error, lines}
  defp forbid({:error, lines}, more), do: {:error, lines ++ more}

  defp ceiling_notes(_count, nil, _path), do: []

  defp ceiling_notes(count, ceiling, path) do
    Enum.reject([ceiling_note(count, ceiling, path)], &is_nil/1) ++
      if count < ceiling,
        do: [
          "#{count} `(unenforced)` rules, under the #{ceiling} in #{path}; `mix gatehouse.doc_rules --write` lowers it"
        ],
        else: []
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
  def docs(root \\ Config.root()),
    do: for(path <- paths(root), do: {path, File.read!(Path.join(root, path))})

  @doc "`known/2` over the project's gate steps, its `known:` refs and its tracked files."
  def repo_known(root \\ Config.root()), do: known(gate_steps(root), tracked(root))

  @doc "The `(unenforced)` ceiling of the project at `root`."
  def ceiling(root \\ Config.root()), do: root |> read_file(:unenforced) |> read_ceiling()

  @doc "The byte ceilings of the project at `root`."
  def byte_ceilings(root \\ Config.root()), do: root |> read_file(:bytes) |> read_bytes()

  defp read_file(root, key),
    do: root |> Path.join(Keyword.fetch!(settings(root), key)) |> File.read!()

  @doc false
  @spec gate_steps(Path.t()) :: MapSet.t()
  def gate_steps(root) do
    config = Config.read(root)
    sections = Gatehouse.Table.sections(Gatehouse.Gates.module(config))

    for {_gate, steps} <- Gatehouse.Table.lists(sections, config),
        step <- steps,
        into: MapSet.new(["doc_rules" | settings(root)[:known]]),
        do: step.name
  end

  defp tracked(root) do
    {out, 0} = System.cmd("git", ["ls-files"], cd: root)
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
