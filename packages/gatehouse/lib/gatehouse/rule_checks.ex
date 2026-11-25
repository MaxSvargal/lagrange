defmodule Gatehouse.RuleChecks do
  @moduledoc """
  A rule line names the check that enforces it (`verification/FR-1253`).

  A rule line is a list item of a package's usage rules, a skill or an agent
  rules file whose text, code spans aside, holds SHALL, MUST, never or
  always. It ends with `(check: NAME)`, each name a gate step, a source
  rule, `boundary` or a Spark verifier module, or with `(advisory: REASON)`.
  A name that resolves to nothing fails. A file whose lines with neither
  outnumber its row in the keyed, down-only ledger fails too.

  The `rule_checks:` section of `.gatehouse.exs`: `paths:` (globs),
  `ceiling:` (the ledger, `"unchecked_rules.ceiling"`) and `known:` (further
  names that resolve).
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.{Bookkeeping, Config, DocRules, Finding}

  @defaults [
    paths: [
      "packages/*/usage-rules.md",
      "packages/*/usage-rules/**/*.md",
      "usage-rules.md",
      ".claude/skills/**/*.md",
      ".claude/rules/**/*.md"
    ],
    ceiling: "unchecked_rules.ceiling",
    known: []
  ]

  @rule ~r/\b(?:SHALL|MUST|[Nn]ever|[Aa]lways)\b/
  @item ~r/\A(?:[-*+]|\d+\.)\s/
  @code_span ~r/(`+).+?\1/
  @citation ~r/\((?:check: (?<check>[^()]+)|advisory: (?<advisory>[^()\s][^()]*))\)\s*\z/
  @module ~r/\A[A-Z]\w*(?:\.[A-Z]\w*)*\z/

  @header "# Rule lines per file that name neither a check nor a reason. Lower a row; never raise one.\n"

  @impl true
  def findings(root) do
    if files(root) == [],
      do: [%Finding{message: "read 0 rule files (`rule_checks: [paths:]`)", advisory: true}],
      else: check(root, known: names(root))
  end

  @doc "The findings under `root`, `known:` the names that resolve beside Spark verifiers."
  @spec check(Path.t(), keyword()) :: [Finding.t()]
  def check(root, opts) do
    known = MapSet.new(opts[:known] ++ settings(root)[:known])
    rows = rows(root)

    Enum.flat_map(files(root), fn rel ->
      rules = rules(root, rel)

      dangling(rel, rules, known) ++ over(rel, rules, Map.get(rows, rel, 0))
    end)
  end

  defp dangling(rel, rules, known) do
    for {block, {:check, names}} <- rules,
        name <- names,
        not MapSet.member?(known, name) and not verifier?(name) do
      %Finding{
        rule: "rule_checks",
        file: rel,
        line: block.line,
        message:
          "`(check: #{name})` names no gate step, source rule, Boundary rule or Spark verifier"
      }
    end
  end

  defp over(rel, rules, row) do
    case for({block, nil} <- rules, do: block.line) do
      lines when length(lines) <= row ->
        []

      lines ->
        [
          %Finding{
            rule: "rule_checks",
            file: rel,
            line: List.last(lines),
            message:
              "#{length(lines)} rule lines with neither `(check: NAME)` nor " <>
                "`(advisory: REASON)`, above the file's row #{row}: lines #{Enum.join(lines, ", ")}"
          }
        ]
    end
  end

  @doc "Whether `name` is a Spark verifier module, loaded or on the code path."
  @spec verifier?(String.t()) :: boolean()
  def verifier?(name) do
    Regex.match?(@module, name) and Spark.Dsl.Verifier in behaviours("Elixir." <> name)
  end

  # A name off the code path is never made an atom.
  defp behaviours(name) do
    attributes =
      case :code.where_is_file(String.to_charlist(name <> ".beam")) do
        :non_existing -> loaded(name)
        beam -> attributes(beam)
      end

    attributes |> Keyword.get_values(:behaviour) |> List.flatten()
  end

  defp attributes(beam) do
    case :beam_lib.chunks(beam, [:attributes]) do
      {:ok, {_module, [attributes: attributes]}} -> attributes
      _unreadable -> []
    end
  end

  defp loaded(name) do
    String.to_existing_atom(name).module_info(:attributes)
  rescue
    _not_loaded -> []
  end

  @doc "The names that resolve in the project at `root`: gate steps, source rules and `boundary`."
  @spec names(Path.t()) :: [String.t()]
  def names(root) do
    modules = Keyword.get(Config.section(:source_rules, root), :modules, [])
    Enum.each(modules, &Code.ensure_loaded!/1)

    ["boundary" | Gatehouse.SourceRules.names(modules)] ++
      MapSet.to_list(DocRules.gate_steps(root))
  end

  @doc """
  Writes the ledger: lowers each row to its file's count and drops the rows
  of gone files; a missing ledger is written with today's counts.
  """
  @spec write(Path.t()) :: :ok
  def write(root) do
    path = ledger(root)
    counts = Map.new(files(root), &{&1, unchecked(root, &1)})

    text =
      case File.read(path) do
        {:ok, text} -> lowered(text, counts)
        {:error, :enoent} -> @header <> first(counts)
      end

    File.write!(path, text)
  end

  defp first(counts) do
    for {rel, count} <- Enum.sort(counts), count > 0, into: "", do: "#{rel} #{count}\n"
  end

  defp lowered(text, counts) do
    {_gone, text} = Bookkeeping.stale(:keyed, text, &(Map.get(counts, &1, 0) > 0))

    text
    |> String.split("\n")
    |> Enum.map_join("\n", fn line ->
      with [rel, value] <- String.split(line),
           {row, ""} <- Integer.parse(value),
           count when is_integer(count) and count < row <- counts[rel] do
        "#{rel} #{count}"
      else
        _ -> line
      end
    end)
  end

  defp unchecked(root, rel),
    do: Enum.count(rules(root, rel), &match?({_block, nil}, &1))

  defp rules(root, rel) do
    for block <- DocRules.blocks(File.read!(Path.join(root, rel))),
        Regex.match?(@item, block.text),
        Regex.match?(@rule, String.replace(block.text, @code_span, " ")),
        do: {block, citation(block.text)}
  end

  defp citation(text) do
    case Regex.named_captures(@citation, text) do
      %{"check" => names} when names != "" ->
        {:check, names |> String.split(",") |> Enum.map(&String.trim/1)}

      %{"advisory" => reason} when reason != "" ->
        :advisory

      _none ->
        nil
    end
  end

  defp rows(root) do
    case File.read(ledger(root)) do
      {:ok, text} ->
        for {_n, %{key: rel, values: [count]}} <- Bookkeeping.numbered(:keyed, text),
            into: %{},
            do: {rel, String.to_integer(count)}

      {:error, :enoent} ->
        %{}
    end
  end

  defp files(root) do
    root
    |> Gatehouse.SourceRules.listed(settings(root)[:paths], excluded: true)
    |> Enum.filter(&File.regular?(Path.join(root, &1)))
    |> Enum.uniq()
  end

  defp ledger(root), do: Path.join(root, settings(root)[:ceiling])

  defp settings(root),
    do: :rule_checks |> Config.section(root) |> Keyword.validate!(@defaults)
end
