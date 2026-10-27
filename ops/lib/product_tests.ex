defmodule Ops.ProductTests do
  @moduledoc """
  What form a product test takes, what it may name and how many of each an
  app holds against its `test.ceiling` (`testing/FR-011` to `FR-015`);
  `Gatehouse.Tests.Speed` times its run. The duplicate-key and sync scans
  are `Ops.PackageTests`'; sleeps are `source_rules`' (`testing/FR-053`).

  An app is `dir/test`; `dir/test.ceiling` holds `hand_written N`,
  `unkeyed N`, `slow N`, `sync N`, `support_lines N` (the lines under
  `dir/test/support`, a ceiling, so reported), `idle_db N` (`testing/FR-021`, read
  against `dir/_build/test/idle_db.tsv` when a full run wrote it),
  `machine_global_sync N` (`testing/FR-028`, when `dir/test/shares.exs`
  declares the shared resources), `polls N` (`testing/FR-047`: the lines
  `LagrangeGen.TestHygiene`'s `polls` row matches), `browser_acts N` (`verification/FR-062`: the
  journey acts that run in a browser), `framework_ids N` (`testing/FR-022`: the
  test files that tag a requirement a framework capability holds) and `wall N` (seconds).
  """

  @apps ["apps/axonn", "apps/axonn_web", "apps/axonn_admin"]
  @counted [
    "hand_written",
    "slow",
    "sync",
    "support_lines",
    "polls",
    "browser_acts",
    "framework_ids"
  ]

  @forms [
    companion: ~r/^[ \t]*use\s+Lagrange\.Examples\b/m,
    derived: ~r/^[ \t]*use\s+LagrangeWeb\.Surface\.Test\b/m,
    journey: ~r/^[ \t]*use\s+LagrangeWeb\.Journey\b/m,
    engine_kit: ~r/^[ \t]*use\s+Lagrange\.Engine\.Test\.Case\b/m,
    conformance: ~r/^[ \t]*use\s+[\w.]*Conformance\b/m
  ]
  @smoke ~r/^[ \t]*use\s+LagrangeWeb\.Journey\s*,[^\n]*\bsmoke:\s*true/m
  @browser ~r/^[ \t]*(@moduletag\s+(:playwright\b|\[?[^\n]*\bplaywright:\s*true)|use\s+AxonnWeb\.BrowserCase\b)/m
  @slow_tag ~r/^[ \t]*@moduletag\s+[^\n]*\bslow:\s*"[^"]*\S[^"]*"/m
  @grader ~r{(^|/)openspec/changes/[^/]+/contract/}
  @source_reads %{
    "test/promoted/split_the_kit_into_generator_and_runtime/split_the_kit_into_generator_and_runtime_test.exs" =>
      "`platform/FR-014` reads `lagrange_app` and `lagrange_gen` source; it was outside this check while they lived under `packages/`"
  }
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
  @claim_reach ~r/^[ \t]*use\s+(Axonn\.DataCase|LagrangeTestKit\.Shares|AxonnWeb\.ConnCase|AxonnAdminWeb\.ConnCase)\b/m

  @case_templates [:ConnCase, :DataCase]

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
  `:framework_subject`: a test whose subject key names a module the `lib` of a
  package outside the `library`, `tenant_runtime` and `platform_client` roles
  defines, matched exactly on the key's module part, in a file that names no
  module a product app's `lib` or test support defines other than its
  `ConnCase` or `DataCase`.
  `:browser`: a module that drives a browser outside a
  `use LagrangeWeb.Journey, smoke: true`. `:source_read`: a line that reads, or binds for a read, a
  path under an app's or package's `lib/`, `test/` or `dev/` (`testing/FR-026`).
  `root:` is the repository root, found from this file when absent.
  """
  @spec findings(Path.t(), :framework_subject | :browser | :source_read, keyword()) ::
          [finding()]
  def findings(dir, kind, opts \\ [])

  def findings(dir, :framework_subject, opts) do
    keyed =
      for test <- Gatehouse.Tests.SuiteChecks.tests(dir),
          key <- test.keys || [],
          is_binary(key),
          do: {test, key}

    root = opts[:root] || root_of(dir)
    modules = if keyed == [], do: %{}, else: framework_modules(root)
    product = if keyed == [], do: MapSet.new(), else: needs_product(dir, root, keyed)

    for {test, key} <- keyed,
        not MapSet.member?(product, test.file),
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
        not Map.has_key?(@source_reads, file),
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
      "unkeyed" =>
        length(Gatehouse.Tests.SuiteChecks.unkeyed(Gatehouse.Tests.SuiteChecks.tests(dir))),
      "slow" => length(slow_files(dir, sources)),
      "sync" => Gatehouse.Tests.SuiteChecks.sync_count(dir),
      "support_lines" => dir |> support_files() |> Enum.map(&line_total(dir, &1)) |> Enum.sum(),
      "polls" => dir |> polls() |> Map.values() |> Enum.sum(),
      "browser_acts" => dir |> browser_acts() |> Map.values() |> Enum.sum(),
      "framework_ids" => length(framework_id_files(dir))
    }
  end

  @doc "The test files of `dir` that tag a requirement a capability in `ops/spec_owners.exs`' `framework` holds."
  @spec framework_id_files(Path.t()) :: [String.t()]
  def framework_id_files(dir) do
    held = framework_ids()

    Enum.filter(test_files(dir), fn file ->
      ~r/"([a-z-]+\/FR-\d+)(?:\/S\d+)?"/
      |> Regex.scan(read(dir, file))
      |> Enum.any?(fn [_, id] -> id in held end)
    end)
  end

  defp framework_ids do
    {%{framework: framework}, _} =
      Code.eval_file(Path.join(Ops.Gates.root(), "ops/spec_owners.exs"))

    for capability <- framework,
        [_, id] <-
          Regex.scan(
            ~r/^### Requirement: `([a-z-]+\/FR-\d+)`/m,
            File.read!(Path.join([Ops.Gates.root(), "openspec/specs", capability, "spec.md"]))
          ),
        into: MapSet.new(),
        do: id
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

  defp poll_count(source), do: length(LagrangeGen.TestHygiene.findings(source, [:polls]))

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
    ceilings = Gatehouse.Tests.SuiteChecks.ceilings(dir)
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
                  "declares `shares:` but uses no claiming case template nor LagrangeTestKit.Shares, " <>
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
    Enum.uniq(tagged ++ MapSet.to_list(Gatehouse.Tests.Speed.slow_baseline(dir)))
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

        "framework_ids" ->
          framework_id_files(dir)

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
    layers = root |> Path.join("ops/layers.exs") |> File.exists?()
    declaration = if layers, do: Ops.Layers.declaration(root), else: [layers: []]

    paths =
      root
      |> Path.join("packages/*/lib/**/*.ex")
      |> Path.wildcard()
      |> Enum.map(&Path.relative_to(&1, root))
      |> Enum.reject(
        &(Ops.Layers.layer(&1, declaration) in [:library, :tenant_runtime, :platform_client])
      )

    for {parts, paths} <- Gatehouse.Tests.Closure.defs(root, paths),
        package = Enum.find_value(paths, &package_of/1),
        into: %{},
        do: {Enum.map_join(parts, ".", &Atom.to_string/1), package}
  end

  defp needs_product(dir, root, keyed) do
    app = Path.relative_to(Path.expand(dir), Path.expand(root))
    files = keyed |> Enum.map(fn {test, _key} -> test.file end) |> Enum.uniq()
    names = Gatehouse.Tests.Closure.names(root, Enum.map(files, &Path.join(app, &1)))
    {defs, product} = owned_defs(root)

    for file <- files,
        parts <- Map.get(names, Path.join(app, file), []),
        Enum.any?(Gatehouse.Tests.Closure.resolve(parts, defs), &MapSet.member?(product, &1)),
        into: MapSet.new(),
        do: file
  end

  defp owned_defs(root) do
    key = {__MODULE__, :owned_defs, root}

    with nil <- :persistent_term.get(key, nil) do
      defs = build_owned_defs(root)
      :persistent_term.put(key, defs)
      defs
    end
  end

  defp build_owned_defs(root) do
    product_globs = ["apps/*/lib/**/*.ex", "apps/*/test/**/*.ex"]

    expand = fn globs ->
      globs
      |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
      |> Enum.map(&Path.relative_to(&1, root))
    end

    product_paths = expand.(product_globs)

    defs =
      Gatehouse.Tests.Closure.defs(root, expand.(["packages/*/lib/**/*.ex"]) ++ product_paths)

    product_paths = MapSet.new(product_paths)

    product =
      for {parts, paths} <- defs,
          List.last(parts) not in @case_templates,
          path <- paths,
          MapSet.member?(product_paths, path),
          into: MapSet.new(),
          do: path

    {defs, product}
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
