defmodule Gatehouse.OpenSpec.ScenarioLinks do
  @moduledoc """
  Which spec scenarios a live test links, which test keys name nothing
  (`testing/FR-016`, `testing/FR-017`). Reads specs, the `trees:` test
  trees and their `source_dirs:` as text; nothing is compiled. A test's key
  is the first of the `tests: [key_tags:]` it holds (`verification/FR-999`). A scenario
  no test keys yet may take a row in the `unlinked:` baseline. Reading no
  scenario, or no keyed test, is an advisory finding (`verification/FR-1001`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @anchor ~r/\{#([^}\s]+)\}/
  @requirement ~r/^#+\s*Requirement:\s*(?:`([^`]+)`|(\S.*))/
  @scenario_heading ~r/^#+\s*Scenario:/
  @scenario_suffix ~r{/S\d+$}
  @id_shape ~r{^(?:[a-z0-9][a-z0-9-]*/)+(?:FR-\d+[a-z]?|[a-z0-9-]+/S\d+)(?:/|$)|^\d+-FR-\d+}
  @subject ~r{^((?:[A-Z]\w*)(?:\.[A-Z]\w*)*)(?:\.([a-z_]\w*[?!]?)(?:/(\d+)(?=/|\#|$))?)?(?=/|\#|$)}
  @declaration ~r/^([ \t]*)(?:defmodule\s+([A-Z][\w.]*)|(defmacro|defdelegate|def)\s+([a-z_]\w*[?!]?)|(end)\b|define(?:_calculation)?[\s(]+:([a-z_]\w*[?!]?))/m

  @doc "The baseline file's path relative to the project root, or `nil`."
  def baseline_path(root \\ Gatehouse.Config.root()),
    do: Gatehouse.OpenSpec.settings(root)[:unlinked]

  @doc """
  Every link and subject finding over the project at `root`. A finding's
  rule is `unlinked`, `baselined_linked`, `stale_row`, `coverage`,
  `orphan_key`, `subject` or `doubled_tag`.
  """
  @impl true
  @spec findings(Path.t()) :: [Finding.t()]
  def findings(root), do: Gatehouse.SourceCache.memoized(fn _memo -> find(root) end)

  defp find(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    upstream = upstream(root, settings)
    [living | _] = held = held(root, settings, upstream)

    known = %{
      scenarios:
        Enum.reduce(held, MapSet.new(), &MapSet.union(MapSet.new(Map.keys(&1.scenarios)), &2)),
      requirements: Enum.reduce(held, MapSet.new(), &MapSet.union(&1.requirements, &2))
    }

    cache? = Path.expand(root) == Path.expand(Gatehouse.Config.root())
    tests = tests(root, settings, cache?)
    baseline_file = settings[:unlinked]
    baseline = baseline(root, baseline_file)
    {covered, coverage} = coverage(root, settings[:coverage], living, Enum.drop(held, 2))
    linked_ids = MapSet.union(linked_ids(tests), covered)
    linked = &MapSet.member?(linked_ids, &1)

    unlinked =
      for {id, {file, line}} <- Enum.sort(living.scenarios),
          not linked.(id),
          id not in baseline,
          do:
            finding(
              :unlinked,
              file,
              line,
              "#{id} has no test keyed by it" <> interpolated(id, tests)
            )

    stale =
      for id <- Enum.sort(baseline),
          not Map.has_key?(living.scenarios, id),
          do:
            finding(:stale_row, baseline_file, nil, "#{id} is in no living spec; remove its row")

    baselined_linked =
      for id <- Enum.sort(baseline),
          Map.has_key?(living.scenarios, id),
          linked.(id),
          do:
            finding(:baselined_linked, baseline_file, nil, "#{id} is linked now; remove its row")

    defs =
      Enum.reduce(upstream, definitions(root, settings), fn up, defs ->
        Map.merge(definitions(up), defs, fn _module, theirs, ours -> ours ++ theirs end)
      end)

    keyed = key_findings(tests, known, defs)
    if cache?, do: Gatehouse.SourceCache.save()

    read_none(settings, known, tests, unlinked) ++
      unlinked ++ stale ++ baselined_linked ++ coverage ++ keyed ++ doubled_tags(tests)
  end

  # The test whose interpolated key begins as `id` does, the longest such key
  # first: its value exists only once the file is compiled.
  defp interpolated(id, tests) do
    held = for test <- tests, key <- test.prefixes, String.starts_with?(id, key), do: {key, test}

    case Enum.max_by(held, &byte_size(elem(&1, 0)), fn -> nil end) do
      nil ->
        ""

      {key, test} ->
        "; #{test.file}:#{test.line} holds the interpolated tag `#{key}\#{...}`, which this check " <>
          "does not evaluate: write the full id as a literal"
    end
  end

  # The `coverage:` rows (`verification/FR-1006`, `verification/FR-1007`):
  # the product scenarios a held platform id links, and a finding per row
  # that is malformed or no longer holds.
  defp coverage(_root, nil, _living, _upstream), do: {MapSet.new(), []}

  defp coverage(root, file, living, upstream) do
    platform = fn id ->
      Enum.any?(
        upstream,
        &(Map.has_key?(&1.scenarios, id) or MapSet.member?(&1.requirements, id))
      )
    end

    rows =
      case File.read(Path.join(root, file)) do
        {:ok, text} -> text |> String.split("\n") |> Enum.with_index(1)
        {:error, _} -> []
      end

    results =
      for {text, line} <- rows,
          String.trim(text) != "" and not String.starts_with?(String.trim(text), "#"),
          do: coverage_row(String.split(String.trim(text), "\t"), file, line, living, platform)

    {for({:linked, id} <- results, into: MapSet.new(), do: id),
     for({:finding, finding} <- results, do: finding)}
  end

  defp coverage_row([product, id], file, line, living, platform)
       when product != "" and id != "" do
    cond do
      not Map.has_key?(living.scenarios, product) ->
        {:finding,
         finding(:coverage, file, line, "#{product} is in no living spec; the row is stale")}

      not platform.(id) ->
        {:finding,
         finding(
           :coverage,
           file,
           line,
           "#{product}: no upstream living spec holds #{id}; the row no longer proves it"
         )}

      true ->
        {:linked, product}
    end
  end

  defp coverage_row(_columns, file, line, _living, _platform),
    do:
      {:finding,
       finding(:coverage, file, line, "a row holds two tab-separated columns: product, platform")}

  defp read_none(settings, known, tests, unlinked) do
    trees = Enum.join(settings[:trees], ", ")

    none =
      [
        {MapSet.size(known.scenarios) == 0, Path.join(settings[:root], "specs"),
         "read 0 scenarios: no spec holds a scenario anchor"},
        {unlinked == [] and Enum.all?(tests, &(&1.keys == nil)), nil,
         "read 0 keyed tests under #{trees}"}
      ]

    for {true, file, message} <- none,
        do: %{finding(:read_none, file, nil, message) | advisory: true}
  end

  @doc """
  The findings for `paths`, a diff, or `[]` when it touches no spec, delta, test
  tree, source tree or the baseline. An empty `paths` is a whole-tree run.
  """
  @spec for_diff(Path.t(), [Path.t()]) :: [Finding.t()]
  def for_diff(root, paths) do
    settings = Gatehouse.OpenSpec.settings(root)

    if paths == [] or Enum.any?(paths, &input?(&1, settings)),
      do: findings(root),
      else: []
  end

  defp input?(path, settings) do
    dir = settings[:root]

    path == settings[:unlinked] or path == settings[:coverage] or
      String.starts_with?(path, dir <> "/specs/") or
      Regex.match?(~r{^#{Regex.escape(dir)}/changes/(?!archive/)[^/]+/specs/}, path) or
      Enum.any?(settings[:sources], &under?(path, &1)) or
      Enum.any?(settings[:trees], &project_input?(path, &1, ["test" | settings[:source_dirs]]))
  end

  defp project_input?(path, top, subs) do
    rest = if top == ".", do: path, else: strip(path, top)

    rest != nil and
      (Enum.any?(subs, &under?(rest, &1)) or
         (match?([_app, inner] when inner != "", String.split(rest, "/", parts: 2)) and
            Enum.any?(subs, &under?(rest |> String.split("/", parts: 2) |> List.last(), &1))))
  end

  defp strip(path, top) do
    prefix = String.trim_trailing(top, "/") <> "/"
    if String.starts_with?(path, prefix), do: String.replace_prefix(path, prefix, "")
  end

  defp under?(path, dir), do: String.starts_with?(path, String.trim_trailing(dir, "/") <> "/")

  defp finding(check, file, line, detail),
    do: %Finding{rule: Atom.to_string(check), file: file, line: line, message: detail}

  # -- keys ------------------------------------------------------------------

  @doc """
  Each of `ids` with the `{file, line}` of every test under the `trees:` whose
  key is the id or starts with it and `/`.
  """
  @spec linking_tests(Path.t(), [String.t()]) :: %{String.t() => [{Path.t(), pos_integer()}]}
  def linking_tests(root, ids) do
    tests = tests(root, Gatehouse.OpenSpec.settings(root), false)

    Map.new(ids, fn id ->
      linking =
        for test <- tests,
            Enum.any?(literal_keys(test), &(&1 == id or String.starts_with?(&1, id <> "/"))),
            uniq: true,
            do: {test.file, test.line}

      {id, linking}
    end)
  end

  defp linked_ids(tests) do
    for test <- tests,
        key <- literal_keys(test),
        parts = String.split(key, "/"),
        n <- 1..length(parts),
        into: MapSet.new(),
        do: parts |> Enum.take(n) |> Enum.join("/")
  end

  defp key_findings(tests, known, defs) do
    for test <- tests,
        key <- Enum.uniq(literal_keys(test)),
        finding = key_finding(test, key, known, defs),
        do: finding
  end

  defp doubled_tags(tests) do
    for test <- tests, tag <- test.doubled, uniq: true do
      finding(
        :doubled_tag,
        test.file,
        tag.line,
        "`@#{tag.tag} #{tag.key}:` is given twice and ExUnit keeps only the last: " <>
          "write one `@#{tag.tag} #{tag.key}: [#{Enum.join(tag.values, ", ")}]`, or keep one value"
      )
    end
  end

  defp literal_keys(test), do: Enum.filter(test.keys || [], &is_binary/1) ++ test.prefixes

  defp key_finding(test, key, known, defs) do
    cond do
      held_id(key, known) ->
        nil

      Regex.match?(@id_shape, key) ->
        finding(
          :orphan_key,
          test.file,
          test.line,
          "#{key} names a scenario or requirement no living spec or active change holds"
        )

      true ->
        subject_finding(test, key, defs)
    end
  end

  defp held_id(key, known) do
    parts = String.split(key, "/")
    prefixes = for n <- length(parts)..1//-1, do: Enum.take(parts, n)

    Enum.any?(prefixes, fn prefix ->
      id = Enum.join(prefix, "/")
      MapSet.member?(known.scenarios, id) or requirement_named?(parts, prefix, id, known)
    end)
  end

  defp requirement_named?(parts, prefix, id, known) do
    next = Enum.at(parts, length(prefix))
    MapSet.member?(known.requirements, id) and not (next != nil and next =~ ~r/^S\d+$/)
  end

  defp subject_finding(test, key, defs) do
    case Regex.run(@subject, key) do
      nil ->
        finding(
          :subject,
          test.file,
          test.line,
          "#{key}: the subject is no module, function, scenario or requirement"
        )

      [_, module | rest] ->
        [fun, arity] = Enum.map(rest ++ ["", ""], &blank_to_nil/1) |> Enum.take(2)
        check_defined(test, key, module, fun, arity, defs)
    end
  end

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(value), do: value

  defp check_defined(test, key, module, fun, arity, defs) do
    cond do
      !Map.has_key?(defs, module) ->
        finding(
          :subject,
          test.file,
          test.line,
          "#{key}: #{module} is defined in no lib or test/support"
        )

      fun == nil ->
        nil

      !defines?(defs[module], fun, arity) ->
        wanted = if arity, do: "#{fun}/#{arity}", else: fun

        finding(
          :subject,
          test.file,
          test.line,
          "#{key}: #{module} defines no public #{wanted}"
        )

      true ->
        nil
    end
  end

  defp defines?(funs, fun, nil), do: Enum.any?(funs, &(elem(&1, 0) == fun))

  defp defines?(funs, fun, arity) do
    arity = String.to_integer(arity)
    Enum.any?(funs, fn {name, min, max} -> name == fun and arity in min..max end)
  end

  # -- specs -----------------------------------------------------------------

  @doc "The requirement ids the living specs, the active changes and the upstream specs hold."
  @spec requirements(Path.t()) :: MapSet.t(String.t())
  def requirements(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    Gatehouse.SourceCache.memoized(fn _memo ->
      root
      |> held(settings, upstream(root, settings))
      |> Enum.reduce(MapSet.new(), &MapSet.union(&1.requirements, &2))
    end)
  end

  defp held(root, settings, upstream) do
    dir = settings[:root]
    living = ids(listed(root, "#{dir}/specs/**/*.md"), root)
    active = ids(active_delta_files(root, dir), root)
    [living, active | Enum.map(upstream, &upstream_ids/1)]
  end

  defp upstream(root, settings),
    do: for(dir <- settings[:upstream], do: Path.expand(dir, root))

  defp upstream_ids(root) do
    dir = Gatehouse.OpenSpec.settings(root)[:root]
    ids(listed(root, "#{dir}/specs/**/*.md"), root)
  end

  defp active_delta_files(root, openspec) do
    for file <- listed(root, "#{openspec}/changes/*/specs/**/*.md"),
        not String.starts_with?(file, Path.join([root, openspec, "changes/archive"]) <> "/"),
        do: file
  end

  # The files git lists under `root` matching `glob`, read once per run with
  # the other checks that list them (`gates/FR-028`); a walk outside a checkout.
  defp listed(root, glob),
    do: for(file <- Gatehouse.SourceRules.listed(root, glob), do: Path.join(root, file))

  # ⚠️ nil, a walk, when git lists no test file there, as under an ignored tree.
  defp test_files(root, dir) do
    prefix = if dir == ".", do: "", else: dir <> "/"

    case Gatehouse.SourceRules.listed(root, prefix <> "test/**/*.{ex,exs}") do
      [] -> nil
      files -> for file <- files, do: String.replace_prefix(file, prefix, "")
    end
  end

  defp source_glob("."), do: "**/*.{ex,exs}"
  defp source_glob(dir), do: dir <> "/**/*.{ex,exs}"

  defp ids(files, root) do
    rows =
      for file <- Enum.sort(files),
          {text, line} <- file |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          row <- heading_ids(text, Path.relative_to(file, root), line),
          do: row

    scenarios = for {:scenario, id, file, line} <- rows, into: %{}, do: {id, {file, line}}
    requirements = for {:requirement, id} <- Enum.map(rows, &requirement_row/1), do: id

    %{scenarios: scenarios, requirements: MapSet.new(requirements)}
  end

  defp requirement_row({:scenario, id, _, _}),
    do: {:requirement, Regex.replace(@scenario_suffix, id, "")}

  defp requirement_row({:requirement, id}), do: {:requirement, id}

  defp heading_requirement([_, quoted]), do: [{:requirement, quoted}]

  defp heading_requirement([_, "", title]) do
    case Gatehouse.OpenSpec.Ids.leading_id(title) do
      nil -> []
      id -> [{:requirement, id}]
    end
  end

  defp heading_ids(text, file, line) do
    cond do
      Regex.match?(@scenario_heading, text) ->
        for [_, id] <- Regex.scan(@anchor, text), do: {:scenario, id, file, line}

      match = Regex.run(@requirement, text) ->
        heading_requirement(match)

      true ->
        []
    end
  end

  defp baseline(_root, nil), do: MapSet.new()

  # A row is its scenario id; an owner and end date after `#` are the
  # debt check's (`testing/FR-929`).
  defp baseline(root, file) do
    case File.read(Path.join(root, file)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            trimmed = String.trim(line),
            trimmed != "" and not String.starts_with?(trimmed, "#"),
            into: MapSet.new(),
            do: Gatehouse.Bookkeeping.row(:register, line).key

      {:error, _} ->
        MapSet.new()
    end
  end

  # -- definitions -----------------------------------------------------------

  defp read_declared(file),
    do: Gatehouse.SourceCache.fetch(__MODULE__, :declared, file, &declared/1, portable: true)

  defp source_dirs(root, settings) do
    trees =
      for app <- app_dirs(root, settings),
          dir <- settings[:source_dirs],
          do: Path.join([root, app, dir])

    Enum.filter(Enum.map(settings[:sources], &Path.join(root, &1)) ++ trees, &File.dir?/1)
  end

  @doc """
  The project directories under `root` the `trees:` name: a tree with a
  `test/` directory is one, else each of its subdirectories with one is.
  """
  def app_dirs(root, settings \\ nil) do
    settings = settings || Gatehouse.OpenSpec.settings(root)

    for top <- settings[:trees],
        dir <- if(File.dir?(Path.join([root, top, "test"])), do: [top], else: children(root, top)),
        do: dir
  end

  defp children(root, top) do
    for dir <- root |> Path.join(top) |> Path.join("*") |> Path.wildcard() |> Enum.sort(),
        File.dir?(Path.join(dir, "test")),
        do: Path.relative_to(dir, root)
  end

  @doc "Each module defined under `root`'s source directories, with its public `{name, min_arity, max_arity}` functions."
  def definitions(root, settings \\ nil) do
    settings = settings || Gatehouse.OpenSpec.settings(root)

    Gatehouse.SourceCache.memoized(fn _memo ->
      Gatehouse.SourceCache.once({__MODULE__, :definitions, root, settings}, fn _ ->
        for dir <- source_dirs(root, settings),
            file <- listed(root, source_glob(Path.relative_to(dir, root))),
            {module, funs} <- read_declared(file),
            reduce: %{} do
          defs -> Map.update(defs, module, funs, &(&1 ++ funs))
        end
      end)
    end)
  end

  defp declared(source) do
    {modules, _stack} =
      @declaration
      |> Regex.scan(source, return: :index)
      |> Enum.reduce({%{}, []}, fn groups, {modules, stack} ->
        declare(source, groups, modules, stack)
      end)

    Map.to_list(modules)
  end

  defp declare(source, [_whole, indent | groups], modules, stack) do
    indent = elem(indent, 1)

    [module, kind, fun, ending, interface] =
      (groups ++ List.duplicate({-1, 0}, 5)) |> Enum.take(5) |> Enum.map(&slice(source, &1))

    open = Enum.drop_while(stack, fn {i, _} -> i >= indent end)

    cond do
      module ->
        full = if open == [], do: module, else: elem(hd(open), 1) <> "." <> module
        {Map.put_new(modules, full, []), [{indent, full} | open]}

      ending ->
        {modules, open}

      interface && stack != [] ->
        {_, owner} = hd(stack)
        entries = [{interface, 0, 8}, {interface <> "!", 0, 8}]
        {Map.update!(modules, owner, &(entries ++ &1)), stack}

      kind && stack != [] ->
        {_, owner} = hd(stack)
        {from, len} = Enum.at(groups, 2)
        entry = function(fun, binary_part(source, from + len, byte_size(source) - from - len))
        {Map.update!(modules, owner, &[entry | &1]), stack}

      true ->
        {modules, stack}
    end
  end

  defp slice(_source, {-1, _}), do: nil
  defp slice(source, {from, len}), do: binary_part(source, from, len)

  defp function(name, rest) do
    {min, max} = arity(rest)
    {name, min, max}
  end

  defp arity("(" <> rest), do: rest |> args(0, "", []) |> arity_range()
  defp arity(_rest), do: {0, 0}

  defp arity_range([]), do: {0, 0}

  defp arity_range(args) do
    defaults = Enum.count(args, &String.contains?(&1, "\\\\"))
    {length(args) - defaults, length(args)}
  end

  defp args(<<>>, _depth, current, done), do: finish(current, done)
  defp args(")" <> _rest, 0, current, done), do: finish(current, done)

  defp args("," <> rest, 0, current, done), do: args(rest, 0, "", [current | done])

  defp args(<<c, rest::binary>>, depth, current, done) when c in ~c"([{",
    do: args(rest, depth + 1, current <> <<c>>, done)

  defp args(<<c, rest::binary>>, depth, current, done) when c in ~c")]}",
    do: args(rest, depth - 1, current <> <<c>>, done)

  defp args("\"" <> rest, depth, current, done) do
    {string, rest} = string(rest, "")
    args(rest, depth, current <> "\"" <> string, done)
  end

  defp args(<<c, rest::binary>>, depth, current, done),
    do: args(rest, depth, current <> <<c>>, done)

  defp finish(current, done) do
    all = Enum.reverse([current | done])
    if Enum.all?(all, &(String.trim(&1) == "")), do: [], else: all
  end

  defp string("\\" <> <<c, rest::binary>>, acc), do: string(rest, acc <> "\\" <> <<c>>)
  defp string("\"" <> rest, acc), do: {acc <> "\"", rest}
  defp string(<<c, rest::binary>>, acc), do: string(rest, acc <> <<c>>)
  defp string(<<>>, acc), do: {acc, ""}

  # -- test trees ------------------------------------------------------------

  defp tests(root, settings, cache?) do
    key_tags = Gatehouse.Tests.Settings.get(root).key_tags

    for dir <- app_dirs(root, settings),
        test <-
          Gatehouse.Tests.SuiteChecks.tests(Path.join(root, dir),
            cache: cache?,
            key_tags: key_tags,
            files: test_files(root, dir)
          ),
        do: %{test | file: if(dir == ".", do: test.file, else: Path.join(dir, test.file))}
  end
end
