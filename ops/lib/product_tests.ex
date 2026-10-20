if !Code.ensure_loaded?(Ops.TestKitPaths), do: Code.require_file("test_kit_paths.ex", __DIR__)
if !Code.ensure_loaded?(Ops.PackageTests), do: Code.require_file("package_tests.ex", __DIR__)
if !Code.ensure_loaded?(Ops.TestClosure), do: Code.require_file("test_closure.ex", __DIR__)
if !Code.ensure_loaded?(Ops.JourneyActs), do: Code.require_file("journey_acts.ex", __DIR__)

defmodule Ops.ProductTests do
  @moduledoc """
  What form a product test takes, what it may name, how many of each an app
  holds against its `test.ceiling`, and how long its run took
  (`testing/FR-011` to `FR-015`). The duplicate-key and sync scans are
  `Ops.PackageTests`'; sleeps are `source_rules`' (`testing/FR-053`).

  An app is `dir/test`; `dir/test.ceiling` holds `hand_written N`,
  `unkeyed N`, `slow N`, `sync N`, `support_lines N` (the lines under
  `dir/test/support`, a ceiling, so reported), `idle_db N` (`testing/FR-021`, read
  against `dir/_build/test/idle_db.tsv` when a full run wrote it),
  `machine_global_sync N` (`testing/FR-028`, when `dir/test/shares.exs`
  declares the shared resources), `polls N` (`testing/FR-047`: poll-helper
  calls and monotonic-deadline arithmetic), `browser_acts N` (`verification/FR-062`: the
  journey acts that run in a browser) and `wall N` (seconds). Nothing is compiled: readers load this file with
  `Code.require_file/2`.
  """

  @apps ["apps/axonn", "apps/axonn_web", "apps/axonn_admin"]
  @counted ["hand_written", "slow", "sync", "support_lines", "polls", "browser_acts"]
  @slow_ms 2_000
  @wall_margin 1.2
  @slowest 5

  @forms [
    companion: ~r/^[ \t]*use\s+Axonn\.Examples\b/m,
    derived: ~r/^[ \t]*use\s+AxonnWeb\.Surface\.Test\b/m,
    journey: ~r/^[ \t]*use\s+AxonnWeb\.Journey\b/m,
    engine_kit: ~r/^[ \t]*use\s+Axonn\.Engine\.Test\.Case\b/m,
    conformance: ~r/^[ \t]*use\s+[\w.]*Conformance\b/m
  ]
  @smoke ~r/^[ \t]*use\s+AxonnWeb\.Journey\s*,[^\n]*\bsmoke:\s*true/m
  @browser ~r/^[ \t]*(@moduletag\s+(:playwright\b|\[?[^\n]*\bplaywright:\s*true)|use\s+AxonnWeb\.BrowserCase\b)/m
  @slow_tag ~r/^[ \t]*@moduletag\s+[^\n]*\bslow:\s*"[^"]*\S[^"]*"/m
  @grader ~r{(^|/)openspec/changes/[^/]+/contract/}
  @source_read ~r/\b(File\.(read!?|stream!|ls!?|exists\?|regular\?)|Path\.wildcard)\(/
  @tree ~S{(lib|test|dev)(/|"|\b)}
  @repo_path Regex.compile!(
               ~S{(File\.\w+!?|Path\.wildcard)\("(\.\./)*} <>
                 @tree <>
                 ~S'|(apps|packages|{apps,packages})/[^"\s]*\b' <>
                 @tree <> ~S{|\[[^\]]*"(apps|packages)"[^\]]*"} <> @tree
             )
  @tree_root ~r{(^|"|\.\./|(apps|packages)/[^/"]+/)(lib|test|dev)\b}
  @inline ~r{(__DIR__|File\.cwd!?\().*"(\.\./)*(lib|test|dev)/}
  @rooted ~r/__DIR__|File\.cwd!?\(|repo_root\(|@\w*root\b|@umbrella\b/
  @path_attribute ~r/^[ \t]*@(\w+)\s+(.*)$/m
  @binding ~r/^[ \t]*\w+\s*=\s*Path\.(join|expand)\(/
  @machine_global ~r/^[ \t]*@(?:module|describe)?tag\s*\(?\s*(?::machine_global\b|machine_global:\s*true)/m
  @top_sync ~r/^ {0,2}use\s+[\w.]+.*\basync:\s*false/
  @sync_reason ~r/^\s*#\s*Sync:\s*(.*)$/
  @shares_tag ~r/^[ \t]*@moduletag\s+[^\n]*\bshares:/m
  @poll ~r/\bEventually\.\w+[!?]?\(|(?<![.\w:])(?:holds\?|value!|eventually|wait_until)\(/
  @poll_definition ~r/\bdefp?\s+(?:holds\?|value!|eventually|wait_until)\(/
  @deadline ~r/System\.monotonic_time\([^)]*\)\s*[-+<>]|[-<>]\s*System\.monotonic_time\(/
  @claim_reach ~r/^[ \t]*use\s+(Axonn\.DataCase|AxonnTestKit\.Shares)\b/m

  @type finding :: Ops.PackageTests.finding()

  @doc "The product apps under the repository root, relative to it."
  def apps, do: @apps

  @doc "Each test file under `dir/test` with its form."
  @spec forms(Path.t()) :: [%{file: String.t(), form: atom()}]
  def forms(dir) do
    for file <- test_files(dir), do: %{file: file, form: form(dir, file)}
  end

  defp form(dir, file) do
    source = read(dir, file)

    cond do
      Regex.match?(@grader, Path.join(Path.expand(dir), file)) ->
        :grader

      found = Enum.find(@forms, fn {_form, use} -> Regex.match?(use, source) end) ->
        elem(found, 0)

      true ->
        :hand_written
    end
  end

  @doc """
  `:framework_subject`: a test whose subject key names a module a framework
  package's `lib` defines, matched exactly on the key's module part.
  `:browser`: a module that drives a browser outside a
  `use AxonnWeb.Journey, smoke: true`. `:source_read`: a line that reads, or binds for a read, a
  path under an app's or package's `lib/`, `test/` or `dev/` (`testing/FR-026`).
  `root:` is the repository root, found from this file when absent.
  """
  @spec findings(Path.t(), :framework_subject | :browser | :source_read, keyword()) ::
          [finding()]
  def findings(dir, kind, opts \\ [])

  def findings(dir, :framework_subject, opts) do
    keyed =
      for test <- Ops.PackageTests.tests(dir),
          key <- test.keys || [],
          is_binary(key),
          do: {test, key}

    modules = if keyed == [], do: %{}, else: framework_modules(opts[:root] || root_of(dir))

    for {test, key} <- keyed,
        module = module_part(key),
        package = Map.get(modules, module),
        do: %{
          file: test.file,
          line: test.line,
          detail: "#{key} names #{module}, which #{package} defines; its test belongs there"
        }
  end

  def findings(dir, :browser, _opts) do
    for file <- test_files(dir),
        source = read(dir, file),
        hit = Regex.run(@browser, source),
        not Regex.match?(@smoke, source),
        do: %{
          file: file,
          line: line_of(source, hd(hit)),
          detail: "drives a browser outside a smoke journey: #{String.trim(hd(hit))}"
        }
  end

  def findings(dir, :source_read, _opts) do
    for file <- test_files(dir),
        source = read(dir, file),
        {rooted, named} = path_attributes(source),
        reads? = Regex.match?(@source_read, source),
        {text, line} <- Enum.with_index(String.split(source, "\n"), 1),
        Regex.match?(@source_read, text) or (reads? and Regex.match?(@binding, text)),
        source_line?(text, rooted, named),
        do: %{
          file: file,
          line: line,
          detail:
            "reads source to assert a rule about it; the rule belongs in a gate: #{String.trim(text)}"
        }
  end

  # Attributes holding a path into the repository (`rooted`) and those naming
  # a `lib/`, `test/` or `dev/` path in it (`named`).
  defp path_attributes(source) do
    attributes = Regex.scan(@path_attribute, source)

    rooted =
      for [_, name, value] <- attributes,
          Regex.match?(@rooted, value) or Regex.match?(@repo_path, value),
          do: name

    named =
      for [_, name, value] <- attributes,
          name in rooted and (Regex.match?(@repo_path, value) or Regex.match?(@tree_root, value)),
          do: name

    {rooted, named}
  end

  defp source_line?(text, rooted, named) do
    joined =
      Enum.any?(rooted, fn name ->
        Regex.match?(~r/@#{name}\b[^"]*"(\.\.\/)*(lib|test|dev)\b/, text)
      end)

    not (text =~ "fixtures") and
      (Regex.match?(@repo_path, text) or joined or Regex.match?(@inline, text) or
         Regex.match?(~r/repo_root\(\)[^"]*"(\.\.\/)*(lib|test|dev)\b/, text) or
         Enum.any?(named, &Regex.match?(~r/@#{&1}\b/, text)))
  end

  @doc "The counts `test.ceiling` holds for an app, without `wall`."
  def counts(dir) do
    forms = forms(dir)
    sources = Enum.map(forms, & &1.file)

    %{
      "hand_written" => Enum.count(forms, &(&1.form == :hand_written)),
      "unkeyed" => length(Ops.PackageTests.unkeyed(Ops.PackageTests.tests(dir))),
      "slow" => length(slow_files(dir, sources)),
      "sync" => Ops.PackageTests.sync_count(dir),
      "support_lines" => dir |> support_files() |> Enum.map(&line_total(dir, &1)) |> Enum.sum(),
      "polls" => dir |> polls() |> Map.values() |> Enum.sum(),
      "browser_acts" => dir |> browser_acts() |> Map.values() |> Enum.sum()
    }
  end

  @doc "Each journey file of `dir` with the number of its acts that run in a browser."
  @spec browser_acts(Path.t()) :: %{String.t() => pos_integer()}
  def browser_acts(dir) do
    for file <-
          dir
          |> Path.join("test/axonn_web/{browser,journeys}/**/*_test.exs")
          |> Path.wildcard()
          |> Enum.sort(),
        count = Enum.count(Ops.JourneyActs.acts([file]), &(&1.needs == :browser)),
        count > 0,
        into: %{},
        do: {Path.relative_to(file, dir), count}
  end

  @doc "Each test file of `dir` that waits by polling, with its number of polling waits."
  @spec polls(Path.t()) :: %{String.t() => pos_integer()}
  def polls(dir) do
    for file <- test_files(dir),
        count = poll_count(read(dir, file)),
        count > 0,
        into: %{},
        do: {file, count}
  end

  defp poll_count(source) do
    calls = length(Regex.scan(@poll, source)) - length(Regex.scan(@poll_definition, source))

    deadlines =
      source |> String.split("\n") |> Enum.count(&Regex.match?(@deadline, &1))

    max(calls, 0) + deadlines
  end

  @doc """
  Every finding over `dir`: each count over its row in `dir/test.ceiling`,
  naming the files (or, for `unkeyed`, the tests) behind it; `changed:` narrows
  the names to those files. Findings that measure a ceiling carry
  `report: true` and never fail a gate (`testing/FR-059`); source reads
  (`testing/FR-026`), framework subjects (`testing/FR-022`) and the
  machine-global reasons are rules and do.
  """
  @spec check(Path.t(), keyword()) :: {:ok, []} | {:over, [finding()]}
  def check(dir, opts \\ []) do
    ceilings = Ops.PackageTests.ceilings(dir)
    counts = counts(dir)

    over =
      for key <- @counted,
          count = counts[key],
          ceiling = Map.get(ceilings, key),
          over?(key, count, ceiling),
          file <- named(dir, key, opts[:changed]),
          do: %{
            file: file,
            line: nil,
            report: true,
            detail: "#{key} #{count} > #{ceiling || "no row"}"
          }

    findings =
      over ++
        machine_global(dir, ceilings, opts[:changed]) ++
        idle_db(dir, ceilings) ++
        Ops.PackageTests.findings(dir, :overlap, opts) ++
        findings(dir, :source_read) ++ findings(dir, :framework_subject, opts)

    case findings do
      [] -> {:ok, []}
      findings -> {:over, findings}
    end
  end

  defp over?("polls", count, nil), do: count > 0
  defp over?(_key, count, ceiling), do: ceiling == nil or count > ceiling

  @doc """
  The machine-global files of `dir` (`testing/FR-028`) that are serial at the
  top level, each with the line of its `use` and its `# Sync:` reason (`nil`
  when there is none).
  """
  @spec machine_global_sync(Path.t()) :: [
          %{file: String.t(), line: pos_integer(), reason: String.t() | nil}
        ]
  def machine_global_sync(dir) do
    for file <- test_files(dir),
        source = read(dir, file),
        Regex.match?(@machine_global, source),
        lines = String.split(source, "\n"),
        {text, n} <- Enum.with_index(lines, 1),
        Regex.match?(@top_sync, text),
        do: %{file: file, line: n, reason: reason_above(lines, n)}
  end

  @doc "The resource names `dir/test/shares.exs` declares, or `nil` when it does not exist."
  @spec declared_shares(Path.t()) :: [atom()] | nil
  def declared_shares(dir) do
    path = Path.join(dir, "test/shares.exs")
    if File.exists?(path), do: path |> Code.eval_file() |> elem(0) |> Keyword.keys()
  end

  defp machine_global(dir, ceilings, changed) do
    case declared_shares(dir) do
      nil ->
        []

      declared ->
        serial = machine_global_sync(dir)
        names = Enum.map_join(declared, ", ", &Atom.to_string/1)

        reasons =
          for %{reason: reason} = s <- serial,
              not declared_reason?(reason, declared),
              do: %{
                file: s.file,
                line: s.line,
                detail:
                  "a machine-global module's `# Sync:` reason must begin with declared names " <>
                    "(#{names}): #{reason || "no reason"}"
              }

        unreached =
          for file <- test_files(dir),
              source = read(dir, file),
              hit = Regex.run(@shares_tag, source),
              not Regex.match?(@claim_reach, source),
              do: %{
                file: file,
                line: line_of(source, hd(hit)),
                detail:
                  "declares `shares:` but neither uses Axonn.DataCase nor AxonnTestKit.Shares, " <>
                    "so nothing claims them"
              }

        ceiling = Map.get(ceilings, "machine_global_sync")
        count = length(serial)

        over =
          if ceiling == nil or count > ceiling do
            files = Enum.map(serial, & &1.file)
            files = if changed, do: Enum.filter(files, &(&1 in changed)), else: files

            for file <- if(files == [], do: [nil], else: files),
                do: %{
                  file: file,
                  line: nil,
                  report: true,
                  detail: "machine_global_sync #{count} > #{ceiling || "no row"}"
                }
          else
            []
          end

        reasons ++ unreached ++ over
    end
  end

  defp reason_above(lines, n) do
    above = lines |> Enum.take(n - 1) |> Enum.reverse() |> Enum.find(&(String.trim(&1) != ""))

    case above && Regex.run(@sync_reason, above) do
      [_, reason] -> String.trim(reason)
      _ -> nil
    end
  end

  defp declared_reason?(nil, _declared), do: false

  defp declared_reason?(reason, declared) do
    declared = Enum.map(declared, &Atom.to_string/1)

    names =
      reason
      |> String.split("--", parts: 2)
      |> hd()
      |> String.split(",")
      |> Enum.map(&String.trim/1)

    names != [""] and Enum.all?(names, &(&1 in declared))
  end

  defp idle_db(dir, ceilings) do
    with {:ok, text} <- File.read(Path.join(dir, "_build/test/idle_db.tsv")),
         rows = String.split(text, "\n", trim: true),
         ceiling = Map.get(ceilings, "idle_db"),
         true <- ceiling == nil or length(rows) > ceiling do
      names = Enum.map_join(rows, ", ", &(&1 |> String.split("\t") |> hd()))

      [
        %{
          file: nil,
          line: nil,
          report: true,
          detail: "idle_db #{length(rows)} > #{ceiling || "no row"}: #{names}"
        }
      ]
    else
      _ -> []
    end
  end

  defp slow_files(dir, sources) do
    tagged = Enum.filter(sources, &Regex.match?(@slow_tag, read(dir, &1)))
    Enum.uniq(tagged ++ MapSet.to_list(slow_baseline(dir)))
  end

  defp named(dir, key, changed) do
    files =
      case key do
        "hand_written" ->
          for %{form: :hand_written, file: f} <- forms(dir), do: f

        "slow" ->
          slow_files(dir, test_files(dir))

        "polls" ->
          dir |> polls() |> Map.keys() |> Enum.sort()

        "browser_acts" ->
          dir |> browser_acts() |> Map.keys() |> Enum.sort()

        "sync" ->
          Enum.filter(
            test_files(dir),
            &(read(dir, &1) =~ ~r/^[ \t]*use\s+[\w.]+.*\basync:\s*false/m)
          )

        "support_lines" ->
          support_files(dir)
      end

    narrowed = if changed, do: Enum.filter(files, &(&1 in changed)), else: files
    if narrowed == [], do: [nil], else: narrowed
  end

  @doc "The app's recorded single-invocation wall clock, in seconds."
  @spec budget(Path.t()) :: {:ok, pos_integer()} | :error
  def budget(dir), do: Map.fetch(Ops.PackageTests.ceilings(dir), "wall")

  @doc """
  A timing report's findings: each file over two seconds with no `slow:`
  reason, and, unless `partial: true`, a run over `budget_s` by more than a
  fifth, naming its five slowest files.
  """
  @spec speed([%{file: String.t(), ms: number(), slow: String.t() | nil}], keyword()) ::
          [finding()]
  def speed(rows, opts) do
    files =
      for %{file: file, ms: ms} = row <- rows,
          ms > @slow_ms,
          row[:slow] in [nil, ""],
          do: %{
            file: file,
            line: nil,
            detail: "#{file} took #{seconds(ms)} with no `slow:` reason"
          }

    budget = Keyword.fetch!(opts, :budget_s)
    wall = Keyword.fetch!(opts, :wall_s)

    run =
      if !opts[:partial] and wall > budget * @wall_margin do
        slowest =
          rows
          |> Enum.sort_by(& &1.ms, :desc)
          |> Enum.take(@slowest)
          |> Enum.map_join(", ", &"#{&1.file} (#{seconds(&1.ms)})")

        [
          %{
            file: nil,
            line: nil,
            report: true,
            detail: "the run took #{wall} s against a #{budget} s budget; slowest: #{slowest}"
          }
        ]
      else
        []
      end

    files ++ run
  end

  defp seconds(ms), do: :erlang.float_to_binary(ms / 1000, decimals: 1) <> " s"

  @doc """
  Reads the timing report `path` as `{rows, wall_s}`, keeping the app's own
  test files: a grader run from outside the app is recorded by absolute path.
  """
  def report(path) do
    %{"files" => files, "wall_ms" => wall_ms} = JSON.decode!(File.read!(path))

    rows =
      for f <- files,
          Path.type(f["file"]) == :relative,
          do: %{file: f["file"], ms: f["ms"], slow: f["slow"]}

    {rows, wall_ms / 1000}
  end

  @doc """
  The post-suite check an app's `test_helper.exs` runs: reads the timing
  report and prints the speed findings. Returns them.
  """
  def after_suite(dir, path, partial?) do
    with true <- File.exists?(path),
         {:ok, budget} <- budget(dir) do
      {rows, wall} = report(path)
      known = slow_baseline(dir)
      rows = Enum.map(rows, &if(&1.file in known, do: %{&1 | slow: "slow.baseline"}, else: &1))
      findings = speed(rows, budget_s: budget, wall_s: Float.round(wall, 1), partial: partial?)

      if findings != [] do
        IO.puts(
          :stderr,
          "\nspeed (testing/FR-014):\n" <> Enum.map_join(findings, "\n", &("  " <> &1.detail))
        )
      end

      findings
    else
      _ -> []
    end
  end

  @doc """
  The files `dir/slow.baseline` names: measured over two seconds alone before
  their app had a reason for each. The list only shrinks.
  """
  @spec slow_baseline(Path.t()) :: MapSet.t(String.t())
  def slow_baseline(dir) do
    case File.read(Path.join(dir, "slow.baseline")) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            line = line |> String.replace(~r/#.*/, "") |> String.trim(),
            line != "",
            into: MapSet.new(),
            do: line

      {:error, _none} ->
        MapSet.new()
    end
  end

  # -- framework namespaces --------------------------------------------------

  defp framework_modules(root) do
    key = {__MODULE__, :framework_modules, root}

    with nil <- :persistent_term.get(key, nil) do
      modules = build_framework_modules(root)
      :persistent_term.put(key, modules)
      modules
    end
  end

  defp build_framework_modules(root) do
    paths =
      root
      |> Path.join("packages/*/lib/**/*.ex")
      |> Path.wildcard()
      |> Enum.map(&Path.relative_to(&1, root))

    for {parts, paths} <- Ops.TestClosure.defs(root, paths),
        package = Enum.find_value(paths, &package_of/1),
        into: %{},
        do: {Enum.map_join(parts, ".", &Atom.to_string/1), package}
  end

  defp package_of(path) do
    case Path.split(path) do
      ["packages", package, "lib" | _] ->
        unless Ops.TestKitPaths.test_kit?(path), do: "packages/" <> package

      _ ->
        nil
    end
  end

  defp module_part(key) do
    key
    |> String.split(["/", "#"], parts: 2)
    |> hd()
    |> String.split(".")
    |> Enum.take_while(&(&1 =~ ~r/^[A-Z]/))
    |> Enum.join(".")
  end

  defp root_of(dir) do
    root = Path.expand("../..", __DIR__)
    if File.dir?(Path.join(root, "packages")), do: root, else: Path.expand(dir)
  end

  # -- files -----------------------------------------------------------------

  defp test_files(dir) do
    dir
    |> Path.join("test/**/*_test.exs")
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, dir))
    |> Enum.sort()
  end

  defp support_files(dir) do
    dir
    |> Path.join("test/support/**/*.{ex,exs}")
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, dir))
    |> Enum.sort()
  end

  defp line_total(dir, file) do
    case dir |> Path.join(file) |> File.read!() |> String.split("\n") do
      [""] -> 0
      lines -> if List.last(lines) == "", do: length(lines) - 1, else: length(lines)
    end
  end

  defp read(dir, file), do: File.read!(Path.join(dir, file))

  defp line_of(source, hit) do
    {index, _} = :binary.match(source, hit)
    source |> binary_part(0, index) |> String.split("\n") |> length()
  end
end
