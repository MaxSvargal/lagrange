defmodule Gatehouse.SourceRules.TestHygiene do
  @moduledoc """
  A project's test-hygiene rows over every test tree (`testing/FR-053`): a
  hit on a line the diff adds is refused with its replacement, and the hits
  already in a tree count against its `test.ceiling` row, whose overflow is
  reported (`testing/FR-059`). A root that is not its own git repository
  counts every line as added.

  `source_rules:` in `.gatehouse.exs` names the `tests:` globs scanned, the
  `seams:` file whose row per rule name maps a permitted file to its reason,
  and `hygiene:`: `rows:`, the module holding the rows (`rules/0`,
  `findings/1,2`, `added_lines/1` and, optionally, `cache_key/0`: what its
  findings read besides their code, such as a builder list, so a change to it
  rescans every file); `projects:`, the globs a clock row's
  own globs are relative to; `clock:`, more files the clock rows read;
  `practices:`, the doc each refusal links; and `since:`, the change a seeded
  ceiling row names. Without `hygiene:` the rules check nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [config: 0, files: 2, lines: 4, rule: 2, seam: 2]

  @impl true
  def rules, do: rules(config())

  @doc "The rules over the `source_rules:` section `config`."
  def rules(config) do
    case config[:hygiene] do
      nil ->
        []

      hygiene ->
        memo = make_ref()
        rows = hygiene[:rows]
        config = Keyword.put(config, :permitted, permitted(config, rows))

        refusals =
          for row <- rows.rules(),
              do: rule(to_string(row.name), &refused(&1, row, config, memo))

        refusals ++
          [
            rule("hygiene_permitted", &stale(&1, config, memo)),
            rule("hygiene_ceiling", &over(&1, config, memo))
          ]
    end
  end

  defp permitted(config, rows) do
    for row <- rows.rules(), into: %{} do
      entries = seam(config, to_string(row.name))
      {row.name, if(is_map(entries), do: entries, else: Map.new(entries, &{&1, "listed"}))}
    end
  end

  @doc """
  Lowers each tree's `test.ceiling` rows to their counts under `root`; `seed:
  true` also writes a missing row at its count.
  """
  def lower(root, opts \\ []) do
    config = Gatehouse.Config.section(:source_rules, root)

    case config[:hygiene] do
      nil ->
        []

      hygiene ->
        lower(root, Keyword.put(config, :permitted, permitted(config, hygiene[:rows])), opts)
    end
  end

  defp lower(root, config, opts) do
    counts = counts(root, scan(root, config, make_ref()).hits)

    for tree <- counts |> Map.keys() |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.sort(),
        path = Path.join([root, tree, "test.ceiling"]),
        text = if(File.regular?(path), do: File.read!(path), else: ""),
        lowered = lower_text(text, tree, counts, config, opts[:seed]),
        lowered != text do
      File.write!(path, lowered)
      Path.join(tree, "test.ceiling")
    end
  end

  defp lower_text(text, tree, counts, config, seed?) do
    hygiene = config[:hygiene]
    held = ceilings(text)

    lowered =
      text
      |> String.split("\n")
      |> Enum.map(fn line ->
        with [key, n | _] <- String.split(line),
             {:ok, rule} <- rule_of(key, hygiene[:rows]),
             count = Map.get(counts, {tree, rule}, 0),
             true <- count < String.to_integer(n) do
          String.replace(line, ~r/^(\S+\s+)\d+/, "\\g{1}#{count}")
        else
          _ -> line
        end
      end)
      |> Enum.join("\n")

    missing =
      for row <- hygiene[:rows].rules(),
          count = Map.get(counts, {tree, row.name}, 0),
          count > 0,
          not Map.has_key?(held, row_key(row.name)),
          do: "#{row_key(row.name)} #{count} # change: #{hygiene[:since]}\n"

    cond do
      !seed? or missing == [] -> lowered
      text == "" -> "# #{tree}'s test-hygiene rows (testing/FR-053).\n" <> Enum.join(missing)
      true -> String.trim_trailing(lowered, "\n") <> "\n" <> Enum.join(missing)
    end
  end

  defp refused(root, row, config, memo) do
    %{hits: hits, added: added, origins: origins} = scan(root, config, memo)
    own = Enum.filter(hits, fn {_rel, rule, _line} -> rule == row.name end)
    counts = Enum.frequencies_by(own, &elem(&1, 0))

    for {rel, _rule, line} <- own,
        added?(added, rel, line),
        counts[rel] > before(root, origins, rel, row.name, config[:hygiene][:rows]),
        do: %{
          file: rel,
          line: line,
          message:
            "use #{row.instead} #{row.hint} (#{config[:hygiene][:practices]}##{row.anchor})"
        }
  end

  defp stale(root, config, memo) do
    %{matched: matched} = scan(root, config, memo)

    for {rule, entries} <- Enum.sort(config[:permitted]),
        {rel, reason} <- Enum.sort(entries),
        not MapSet.member?(matched, {rel, rule}),
        do: %{
          file: rel,
          line: nil,
          message: "permitted for #{rule} (#{reason}), but no longer matches; drop it"
        }
  end

  defp over(root, config, memo) do
    counts = counts(root, scan(root, config, memo).hits)

    for {{tree, rule}, count} <- Enum.sort(counts),
        key = row_key(rule),
        ceiling = Map.get(tree_ceilings(root, tree), key, 0),
        count > ceiling,
        do: %{
          file: Path.join(tree, "test.ceiling"),
          line: nil,
          report: true,
          message: "#{key} #{count} > #{ceiling}; a new hit raises it, `mix fix` lowers it"
        }
  end

  defp counts(_root, hits) do
    hits
    |> Enum.map(fn {rel, rule, _line} -> {tree(rel), rule} end)
    |> Enum.frequencies()
  end

  defp tree(rel), do: rel |> Path.split() |> Enum.take(2) |> Path.join()

  defp row_key(:polls), do: "polls"
  defp row_key(rule), do: "hygiene_#{rule}"

  defp rule_of("polls", _rows), do: {:ok, :polls}

  defp rule_of("hygiene_" <> name, rows) do
    case Enum.find(rows.rules(), &(to_string(&1.name) == name)) do
      nil -> :error
      row -> {:ok, row.name}
    end
  end

  defp rule_of(_key, _rows), do: :error

  defp tree_ceilings(root, tree) do
    path = Path.join([root, tree, "test.ceiling"])
    if File.regular?(path), do: ceilings(File.read!(path)), else: %{}
  end

  defp ceilings(text) do
    for line <- String.split(text, "\n"),
        [key, n | _] <- [String.split(line)],
        not String.starts_with?(key, "#"),
        Integer.parse(n) != :error,
        into: %{},
        do: {key, String.to_integer(n)}
  end

  defp scan(root, config, memo) do
    key = {__MODULE__, memo, root}

    case Process.get(key) do
      nil ->
        scan = scan(root, config)
        Process.put(key, scan)
        scan

      scan ->
        scan
    end
  end

  defp scan(root, config) do
    hygiene = config[:hygiene]
    rows = hygiene[:rows]
    md5 = {rows.module_info(:md5), rows_key(rows)}
    projects = Keyword.get(hygiene, :projects, [])

    tests =
      for rel <- files(root, Keyword.get(config, :tests, [])),
          {rule, line} <- lines(root, rel, {:hygiene, md5}, &test_hits(&1, rows)),
          do: {rel, rule, line}

    clocks =
      for %{trees: {:clock, globs}} = row <- rows.rules(),
          clock = for(project <- projects, glob <- globs, do: Path.join(project, glob)),
          rel <- files(root, Keyword.get(hygiene, :clock, []) ++ clock),
          line <- lines(root, rel, {:hygiene, row.name, md5}, &clock_lines(&1, rows, row.name)),
          do: {rel, row.name, line}

    all = tests ++ clocks

    %{
      hits:
        Enum.reject(all, fn {rel, rule, _} ->
          Map.has_key?(Map.get(config[:permitted], rule, %{}), rel)
        end),
      matched: MapSet.new(all, fn {rel, rule, _} -> {rel, rule} end),
      added: added(root, rows),
      origins: origins(root)
    }
  end

  defp rows_key(rows) do
    Code.ensure_loaded(rows)
    if function_exported?(rows, :cache_key, 0), do: rows.cache_key()
  end

  defp test_hits(source, rows), do: for(f <- rows.findings(source), do: {f.rule, f.line})

  defp clock_lines(source, rows, name), do: for(f <- rows.findings(source, [name]), do: f.line)

  defp added?(:all, _rel, _line), do: true

  defp added?(added, rel, line) do
    case Map.get(added, rel) do
      nil -> false
      :all -> true
      lines -> MapSet.member?(lines, line)
    end
  end

  defp added(root, rows) do
    with {"\n", 0} <- git(root, ["rev-parse", "--show-prefix"]),
         {diff, 0} <- git(root, ["diff", "--unified=0", "--no-color", "--no-ext-diff", "HEAD"]),
         {untracked, 0} <- git(root, ["ls-files", "--others", "--exclude-standard"]) do
      untracked
      |> String.split("\n", trim: true)
      |> Map.new(&{&1, :all})
      |> Map.merge(rows.added_lines(diff))
    else
      _ -> :all
    end
  end

  defp origins(root) do
    case git(root, ["diff", "--name-status", "-M", "HEAD"]) do
      {status, 0} ->
        for line <- String.split(status, "\n", trim: true),
            [kind, from | rest] = String.split(line, "\t"),
            into: %{},
            do: if(String.starts_with?(kind, "R"), do: {hd(rest), from}, else: {from, from})

      _ ->
        %{}
    end
  end

  defp before(root, origins, rel, rule, rows) do
    with {:ok, origin} <- Map.fetch(origins, rel),
         {source, 0} <- git(root, ["show", "HEAD:" <> origin]) do
      source |> rows.findings([rule]) |> length()
    else
      _ -> 0
    end
  end

  # Once per run for the same arguments, shared by every rule process
  # (`testing/FR-1055`).
  defp git(root, args) do
    Gatehouse.SourceCache.once({:git, root, args}, fn _ ->
      System.cmd("git", args, cd: root, stderr_to_stdout: true)
    end)
  end
end
