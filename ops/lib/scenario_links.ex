if !Code.ensure_loaded?(Ops.SourceCache), do: Code.require_file("source_cache.ex", __DIR__)
if !Code.ensure_loaded?(Ops.PackageTests), do: Code.require_file("package_tests.ex", __DIR__)

defmodule Ops.ScenarioLinks do
  @moduledoc """
  Which spec scenarios a live test links, which test keys name nothing
  (`testing/FR-016`, `testing/FR-017`). Reads specs, test trees and `lib`
  source as text; nothing is compiled.
  """

  @baseline "ops/baselines/unlinked_scenarios.baseline"
  @tree_roots ["apps", "packages", "sdk"]
  @source_dirs ["lib", "dev", "priv/repo", "test/support"]
  @anchor ~r/\{#([^}\s]+)\}/
  @requirement ~r/^#+\s*Requirement:\s*`([^`]+)`/
  @scenario_heading ~r/^#+\s*Scenario:/
  @scenario_suffix ~r{/S\d+$}
  @id_shape ~r{^(?:[a-z0-9][a-z0-9-]*/)+(?:FR-\d+[a-z]?|[a-z0-9-]+/S\d+)(?:/|$)|^\d+-FR-\d+}
  @subject ~r{^((?:[A-Z]\w*)(?:\.[A-Z]\w*)*)(?:\.([a-z_]\w*[?!]?)(?:/(\d+)(?=/|\#|$))?)?(?=/|\#|$)}
  @declaration ~r/^([ \t]*)(?:defmodule\s+([A-Z][\w.]*)|(defmacro|defdelegate|def)\s+([a-z_]\w*[?!]?)|(end)\b|define(?:_calculation)?[\s(]+:([a-z_]\w*[?!]?))/m

  @type finding :: %{
          check: :unlinked | :baselined_linked | :stale_row | :orphan_key | :subject,
          file: String.t(),
          line: pos_integer() | nil,
          detail: String.t()
        }

  @doc "The baseline file's path relative to the repository root."
  def baseline_path, do: @baseline

  @doc "Every link and subject finding over the repository at `root`."
  @spec findings(Path.t()) :: [finding()]
  def findings(root) do
    living = ids(Path.wildcard(Path.join(root, "openspec/specs/**/*.md")), root)
    active = ids(active_delta_files(root), root)

    known = %{
      scenarios:
        MapSet.union(
          MapSet.new(Map.keys(living.scenarios)),
          MapSet.new(Map.keys(active.scenarios))
        ),
      requirements: MapSet.union(living.requirements, active.requirements)
    }

    cache? = Path.expand(root) == Path.expand("../..", __DIR__)
    tests = tests(root, cache?)
    baseline = baseline(root)
    linked_ids = linked_ids(tests)
    linked = &MapSet.member?(linked_ids, &1)

    unlinked =
      for {id, {file, line}} <- Enum.sort(living.scenarios),
          not linked.(id),
          id not in baseline,
          do: finding(:unlinked, file, line, "#{id} has no test keyed by it")

    stale =
      for id <- Enum.sort(baseline),
          not Map.has_key?(living.scenarios, id),
          do: finding(:stale_row, @baseline, nil, "#{id} is in no living spec; remove its row")

    baselined_linked =
      for id <- Enum.sort(baseline),
          Map.has_key?(living.scenarios, id),
          linked.(id),
          do: finding(:baselined_linked, @baseline, nil, "#{id} is linked now; remove its row")

    keyed = key_findings(tests, known, definitions(root, cache?))
    if cache?, do: Ops.SourceCache.save()
    unlinked ++ stale ++ baselined_linked ++ keyed
  end

  @doc """
  The findings for `paths`, a diff, or `[]` when it touches no spec, delta, test
  tree, source tree or the baseline. An empty `paths` is a whole-tree run.
  """
  @spec for_diff(Path.t(), [Path.t()]) :: [finding()]
  def for_diff(root, paths) do
    if paths == [] or Enum.any?(paths, &input?/1), do: findings(root), else: []
  end

  defp input?(path) do
    path in [@baseline, "ops/lib/scenario_links.ex"] or
      String.starts_with?(path, "openspec/specs/") or
      Regex.match?(~r{^openspec/changes/(?!archive/)[^/]+/specs/}, path) or
      Regex.match?(~r{^(apps|packages|sdk)/[^/]+/(test|lib|dev|priv/repo)/}, path)
  end

  defp finding(check, file, line, detail),
    do: %{check: check, file: file, line: line, detail: detail}

  # -- keys ------------------------------------------------------------------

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

  defp active_delta_files(root) do
    for dir <- Path.wildcard(Path.join(root, "openspec/changes/*")),
        Path.basename(dir) != "archive",
        file <- Path.wildcard(Path.join(dir, "specs/**/*.md")),
        do: file
  end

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

  defp heading_ids(text, file, line) do
    cond do
      Regex.match?(@scenario_heading, text) ->
        for [_, id] <- Regex.scan(@anchor, text), do: {:scenario, id, file, line}

      match = Regex.run(@requirement, text) ->
        [{:requirement, Enum.at(match, 1)}]

      true ->
        []
    end
  end

  defp baseline(root) do
    case File.read(Path.join(root, @baseline)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            line = String.trim(line),
            line != "" and not String.starts_with?(line, "#"),
            into: MapSet.new(),
            do: line

      {:error, _} ->
        MapSet.new()
    end
  end

  # -- definitions -----------------------------------------------------------

  defp read_declared(file, true),
    do: Ops.SourceCache.fetch(__MODULE__, :declared, file, &declared/1)

  defp read_declared(file, _cache), do: file |> File.read!() |> declared()

  defp source_dirs(root) do
    trees =
      for top <- @tree_roots,
          app <- list(Path.join(root, top)),
          dir <- @source_dirs,
          do: Path.join([root, top, app, dir])

    Enum.filter([Path.join(root, "ops/lib") | trees], &File.dir?/1)
  end

  defp list(dir) do
    case File.ls(dir) do
      {:ok, names} -> Enum.sort(names)
      {:error, _} -> []
    end
  end

  defp source_files(dir) do
    case :file.list_dir_all(dir) do
      {:ok, names} ->
        for name <- Enum.sort(names),
            path = Path.join(dir, name),
            file <- source_files_in(path),
            do: file

      {:error, _} ->
        []
    end
  end

  defp source_files_in(path) do
    cond do
      File.dir?(path) -> source_files(path)
      Path.extname(path) in [".ex", ".exs"] -> [path]
      true -> []
    end
  end

  @doc "Each module defined under `root`'s app, package and `ops` source, with its public `{name, min_arity, max_arity}` functions."
  def definitions(root, cache? \\ false) do
    for dir <- source_dirs(root),
        file <- source_files(dir),
        {module, funs} <- read_declared(file, cache?),
        reduce: %{} do
      defs -> Map.update(defs, module, funs, &(&1 ++ funs))
    end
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

  defp tests(root, cache?) do
    for dir <- tree_dirs(root),
        test <- Ops.PackageTests.tests(Path.join(root, dir), cache: cache?),
        do: %{test | file: Path.join(dir, test.file)}
  end

  defp tree_dirs(root) do
    for top <- @tree_roots,
        dir <- Path.wildcard(Path.join([root, top, "*"])),
        File.dir?(Path.join(dir, "test")),
        do: Path.relative_to(dir, root)
  end
end
