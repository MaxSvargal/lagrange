if !Code.ensure_loaded?(Ops.PackageTests), do: Code.require_file("package_tests.ex", __DIR__)
if !Code.ensure_loaded?(Ops.TestClosure), do: Code.require_file("test_closure.ex", __DIR__)

defmodule Ops.TestOutcomes do
  @moduledoc """
  Where an app test holding a framework or capability-only key belongs
  (`testing/FR-022`): `port:<package>`, `conformance:<port>`, `product`,
  `delete` or `review`, read from the modules its body names directly and
  resolved through `Ops.TestClosure`'s module index. `mix tests.outcomes`
  writes the rows as a TSV. With `--reaches` it classifies every test in the
  files that reach package runtime (`testing/FR-075`) and writes each test's
  reaches, its body's and its local helpers', in the `reaches` column. Not
  compiled into any application.
  """

  @columns ~w(file test key outcome package proposed reason reaches)
  @capability "agents-runs/"

  @type row :: %{
          file: String.t(),
          test: String.t(),
          key: String.t(),
          outcome: String.t(),
          package: String.t(),
          proposed: String.t(),
          reason: String.t(),
          reaches: String.t()
        }

  @doc "The TSV columns, in order."
  def columns, do: @columns

  @doc """
  The app test files under `root` holding a framework-subject or
  capability-only key, relative to `root`.
  """
  @spec candidates(Path.t()) :: [String.t()]
  def candidates(root) do
    modules = package_modules(Ops.TestClosure.build(root, ports: %{}))

    for app <- ["apps/axonn", "apps/axonn_web", "apps/axonn_admin"],
        dir = Path.join(root, app),
        File.dir?(dir),
        test <- Ops.PackageTests.tests(dir),
        held?(key_of(test, Path.join(dir, test.file)), modules),
        uniq: true,
        do: Path.join(app, test.file)
  end

  @doc """
  One row per test in `files` (relative to `root`) whose key is a framework
  module's or capability-only. `ports:` overrides the wired adapters, as
  `%{port => implementation}`. `reaches:` (the `PlatformMechanics` tables)
  takes every test in `files` and fills its `reaches` column.
  """
  @spec classify(Path.t(), [String.t()], keyword()) :: [row()]
  def classify(root, files, opts \\ []) do
    graph = Ops.TestClosure.build(root, ports: %{})
    modules = package_modules(graph)

    index = %{
      graph: graph,
      modules: modules,
      adapters: adapters(root, graph, opts),
      repos: repos(root, graph),
      counterparts: counterparts(graph)
    }

    keys = package_keys(root)
    keyed = keyed_tests(root, files)
    tables = opts[:reaches]

    for file <- files,
        source = File.read!(Path.join(root, file)),
        keyed = Map.get(keyed, file, %{}),
        found = file_reaches(source, tables),
        test <- with_rest(tests(source), found),
        key = Map.get(keyed, test.line) || "",
        tables != nil or held?(key, modules),
        do: row(file, test, key, Map.put(index, :reaches, in_test(found, test)), keys)
  end

  @outside "(outside a test)"

  defp with_rest(tests, []), do: tests

  defp with_rest(tests, found) do
    covered = Enum.flat_map(tests, &in_test(found, &1))

    case Enum.map(found -- covered, &{&1.line, &1.line}) do
      [] -> tests
      spans -> tests ++ [%{name: @outside, line: nil, refs: [], spans: spans}]
    end
  end

  defp file_reaches(_source, nil), do: []

  defp file_reaches(source, tables), do: mechanics(:reaches, [source, tables])

  defp mechanics(fun, args), do: apply(Ops.Gates.SourceRules.PlatformMechanics, fun, args)

  defp in_test(found, test) do
    Enum.filter(found, fn r -> Enum.any?(test.spans, fn {a, b} -> r.line in a..b end) end)
  end

  defp held?(key, modules) when is_binary(key),
    do: String.starts_with?(key, @capability) or Map.has_key?(modules, module_part(key))

  defp held?(_key, _modules), do: false

  defp row(file, test, key, %{modules: modules} = index, keys) do
    reaches = Map.get(index, :reaches, [])

    found =
      Enum.reject(Enum.map(test.refs, &kind(&1, index)), &is_nil/1) ++
        for r <- reaches, r.kind == :queue, do: {:package, "packages/" <> r.package, r.name}

    slug = slug(key, test.name)

    base = %{
      file: file,
      test: test.name,
      key: key,
      outcome: "",
      package: "",
      proposed: "",
      reason: "",
      reaches: Enum.map_join(reaches, "; ", &"#{&1.kind} #{&1.name} (#{&1.package})")
    }

    product = for {:product, m} <- found, do: m
    wired = for {:adapter, port} <- found, do: port
    support = for {:app_support, m} <- found, do: m
    package = for {:package, pkg, m} <- found, do: {pkg, m}
    package_support = for {:package_support, pkg, _m} <- found, do: pkg

    cond do
      product != [] ->
        top = most(product)

        %{
          base
          | outcome: "product",
            proposed: "#{top}/#{slug}",
            reason: "names #{Enum.join(Enum.uniq(product), ", ")}"
        }

      wired != [] and package != [] ->
        port = most(wired)

        %{
          base
          | outcome: "conformance:#{port}",
            package: "packages/axonn_engine",
            proposed: "#{port}/#{slug}",
            reason: "reads the #{port} adapter"
        }

      support != [] ->
        %{
          base
          | outcome: "review",
            reason:
              "app test support with no package counterpart: #{Enum.join(Enum.uniq(support), ", ")}"
        }

      package != [] ->
        owners = Enum.map(package, &elem(&1, 0))
        current = module_part(key)

        pkg =
          owners
          |> Kernel.++(Enum.filter(package_support, &(&1 in owners)))
          |> most(Map.get(modules, current))

        named = for {^pkg, m} <- package, do: m

        proposed =
          if Map.get(modules, current) == pkg, do: key, else: "#{most(named)}/#{slug}"

        if MapSet.member?(Map.get(keys, pkg, MapSet.new()), proposed) do
          %{
            base
            | outcome: "delete",
              package: pkg,
              proposed: proposed,
              reason: "#{pkg} holds #{proposed}"
          }
        else
          %{
            base
            | outcome: "port:#{Path.basename(pkg)}",
              package: pkg,
              proposed: proposed,
              reason: "names only #{pkg}: #{Enum.join(Enum.uniq(named), ", ")}"
          }
        end

      true ->
        %{base | outcome: "review", reason: "names no package or product module"}
    end
  end

  defp most(list, preferred \\ nil) do
    list
    |> Enum.frequencies()
    |> Enum.sort_by(fn {m, n} -> {-n, m != preferred, m} end)
    |> hd()
    |> elem(0)
  end

  defp kind(parts, index) do
    with module when module != nil <- resolve(parts, index.graph.defs) do
      name = Enum.map_join(module, ".", &Atom.to_string/1)
      path = index.graph.defs |> Map.fetch!(module) |> hd()

      cond do
        Map.has_key?(index.adapters, name) ->
          {:adapter, index.adapters[name]}

        Map.has_key?(index.modules, name) ->
          {:package, index.modules[name], name}

        MapSet.member?(index.repos, name) ->
          nil

        Map.has_key?(index.counterparts, name) ->
          {:package_support, index.counterparts[name], name}

        true ->
          by_path(Path.split(path), name)
      end
    end
  end

  defp by_path(["packages", pkg, dir | _], name) when dir in ["test", "dev"],
    do: {:package_support, "packages/" <> pkg, name}

  defp by_path(["apps", _app, "lib" | _], name), do: {:product, name}

  defp by_path(["apps", _app, dir | _], name) when dir in ["test", "dev"],
    do: {:app_support, name}

  defp by_path(_path, _name), do: nil

  defp resolve(parts, defs) do
    lengths = length(parts)..min(2, length(parts))//-1

    Enum.find_value(lengths, fn n ->
      if Map.has_key?(defs, Enum.take(parts, n)), do: Enum.take(parts, n)
    end)
  end

  defp package_modules(graph) do
    for {parts, paths} <- graph.defs,
        package = Enum.find_value(paths, &package_of/1),
        into: %{},
        do: {Enum.map_join(parts, ".", &Atom.to_string/1), package}
  end

  defp package_of(path) do
    case Path.split(path) do
      ["packages", package, "lib" | _] -> "packages/" <> package
      _ -> nil
    end
  end

  defp package_keys(root) do
    for mix <- Path.wildcard(Path.join(root, "packages/*/mix.exs")),
        dir = Path.dirname(mix),
        File.dir?(Path.join(dir, "test")),
        into: %{} do
      keys =
        for test <- Ops.PackageTests.tests(dir),
            key <- test.keys || [],
            is_binary(key),
            into: MapSet.new(),
            do: key

      {Path.relative_to(dir, root), keys}
    end
  end

  # An app module that implements a port `ops/ports.exs` lists: its storage is
  # what a conformance case grades.
  defp adapters(root, graph, opts) do
    case Keyword.fetch(opts, :ports) do
      {:ok, ports} ->
        Map.new(ports, fn {port, impl} -> {inspect(impl), inspect(port)} end)

      :error ->
        ports_file = Path.join(root, "ops/ports.exs")

        if File.regular?(ports_file) do
          {ports, _} = Code.eval_file(ports_file)
          names = MapSet.new(ports, fn {port, _app, _path} -> inspect(port) end)

          for {parts, [path | _]} <- graph.defs,
              ["apps", _app, "lib" | _] <- [Path.split(path)],
              port <- behaviours(Path.join(root, path), parts),
              MapSet.member?(names, port),
              into: %{},
              do: {Enum.map_join(parts, ".", &Atom.to_string/1), port}
        else
          %{}
        end
    end
  end

  defp behaviours(file, parts) do
    name = Enum.map_join(parts, ".", &Atom.to_string/1)
    source = File.read!(file)

    if source =~ ~r/defmodule\s+#{Regex.escape(name)}\s+do/ do
      ~r/@behaviour\s+([A-Z][\w.]*)/ |> Regex.scan(source) |> Enum.map(&List.last/1)
    else
      []
    end
  end

  # The app's repos: a test reads rows through one only because the app wires
  # the database, and the move swaps it for the package's.
  defp repos(root, graph) do
    for {parts, [path | _]} <- graph.defs,
        ["apps", _app, "lib" | _] <- [Path.split(path)],
        File.read!(Path.join(root, path)) =~ ~r/use\s+(AshPostgres|Ecto)\.Repo\b/,
        into: MapSet.new(),
        do: Enum.map_join(parts, ".", &Atom.to_string/1)
  end

  # App test support whose name, after its `TestSupport` or `Test` segment,
  # a package's test support also defines.
  defp counterparts(graph) do
    named =
      for {parts, paths} <- graph.defs,
          path <- paths,
          ["packages", pkg, dir | _] <- [Path.split(path)],
          dir in ["test", "dev"],
          tail = support_tail(parts),
          tail != nil,
          into: %{},
          do: {tail, "packages/" <> pkg}

    for {parts, [path | _]} <- graph.defs,
        ["apps", _app, dir | _] <- [Path.split(path)],
        dir in ["test", "dev"],
        tail = support_tail(parts),
        pkg = Map.get(named, tail),
        pkg != nil,
        into: %{},
        do: {Enum.map_join(parts, ".", &Atom.to_string/1), pkg}
  end

  defp support_tail(parts) do
    case Enum.split_while(parts, &(&1 not in [:TestSupport, :Test])) do
      {_head, [_marker | [_ | _] = tail]} -> tail
      _ -> nil
    end
  end

  @doc "The module part of a key: the text before `/` or `#`, without a trailing `.fun`."
  def module_part(key) do
    key
    |> String.split(["/", "#"], parts: 2)
    |> hd()
    |> String.split(".")
    |> Enum.take_while(&(&1 =~ ~r/^[A-Z]/))
    |> Enum.join(".")
  end

  defp slug(@capability <> rest, name) do
    case String.split(rest, "/", parts: 2) do
      [_stem, slug] -> slug
      _ -> slugify(name)
    end
  end

  defp slug(key, name) do
    case String.split(key, "/", parts: 2) do
      [_module, slug] -> slug
      _ -> slugify(name)
    end
  end

  defp slugify(name) do
    name
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end

  defp keyed_tests(root, files) do
    for app <- files |> Enum.map(&hd(split_app(&1))) |> Enum.uniq(),
        test <- Ops.PackageTests.tests(Path.join(root, app)),
        key = key_of(test, Path.join([root, app, test.file])),
        reduce: %{} do
      acc ->
        Map.update(
          acc,
          Path.join(app, test.file),
          %{test.line => key},
          &Map.put(&1, test.line, key)
        )
    end
  end

  # An interpolated key is read as its source text, `#{...}` included.
  defp key_of(%{keys: keys, line: line}, path) do
    case Enum.find(keys || [], &is_binary/1) do
      nil when is_list(keys) and keys != [] -> interpolated(path, line)
      key -> key
    end
  end

  defp interpolated(path, line) do
    path
    |> File.read!()
    |> String.split("\n")
    |> Enum.slice(max(line - 6, 0), 6)
    |> Enum.reverse()
    |> Enum.find_value(fn text ->
      case Regex.run(~r/(?:subject|scenario):\s*"([^"]+)"/, text) do
        [_, key] -> key
        nil -> nil
      end
    end)
  end

  defp split_app(file) do
    [a, b | rest] = Path.split(file)
    [Path.join(a, b), Path.join(rest)]
  end

  # -- one file's tests, with the modules each names --------------------------

  defp tests(source) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, ast} ->
        {aliases, funs} = scan(ast)
        collect(ast, aliases, {funs, def_spans(ast)}, [])

      _ ->
        []
    end
  end

  defp scan(ast) do
    {_, {aliases, funs}} =
      Macro.prewalk(ast, {%{}, %{}}, fn
        {:alias, _, [{{:., _, [base, :{}]}, _, suffixes} | _]} = node, {aliases, funs} ->
          base = expand(base, aliases)

          aliases =
            Enum.reduce(suffixes, aliases, fn
              {:__aliases__, _, parts}, acc when is_list(base) ->
                Map.put(acc, List.last(parts), base ++ parts)

              _, acc ->
                acc
            end)

          {node, {aliases, funs}}

        {:alias, _, [target | rest]} = node, {aliases, funs} ->
          case expand(target, aliases) do
            nil ->
              {node, {aliases, funs}}

            full ->
              name =
                case rest do
                  [opts] when is_list(opts) ->
                    case Keyword.get(opts, :as) do
                      {:__aliases__, _, [as]} -> as
                      _ -> List.last(full)
                    end

                  _ ->
                    List.last(full)
                end

              {node, {Map.put(aliases, name, full), funs}}
          end

        {kind, _, [head | rest]} = node, {aliases, funs} when kind in [:def, :defp] ->
          case fun_name(head) do
            nil -> {node, {aliases, funs}}
            name -> {node, {aliases, Map.update(funs, name, [rest], &[rest | &1])}}
          end

        node, acc ->
          {node, acc}
      end)

    {aliases, funs}
  end

  defp fun_name({:when, _, [head | _]}), do: fun_name(head)
  defp fun_name({name, _, args}) when is_atom(name) and is_list(args), do: name
  defp fun_name({name, _, nil}) when is_atom(name), do: name
  defp fun_name(_), do: nil

  defp collect({kind, meta, [name | body]}, aliases, {funs, spans}, acc)
       when kind in [:test, :property] and body != [] do
    {refs, called} = refs_in(body, aliases, funs, MapSet.new())
    own = {meta[:line], last_line(body, meta[:line])}

    [
      %{
        name: text(name),
        line: meta[:line],
        refs: Enum.uniq(refs),
        spans: [own | Enum.flat_map(called, &Map.get(spans, &1, []))]
      }
      | acc
    ]
  end

  defp collect({_form, _, args}, aliases, funs, acc) when is_list(args),
    do: Enum.reduce(args, acc, &collect(&1, aliases, funs, &2))

  defp collect({left, right}, aliases, funs, acc),
    do: collect(right, aliases, funs, collect(left, aliases, funs, acc))

  defp collect(list, aliases, funs, acc) when is_list(list),
    do: Enum.reduce(list, acc, &collect(&1, aliases, funs, &2))

  defp collect(_other, _aliases, _funs, acc), do: acc

  defp text(name) when is_binary(name), do: name
  defp text(name), do: Macro.to_string(name)

  defp def_spans(ast) do
    {_, spans} =
      Macro.prewalk(ast, %{}, fn
        {kind, meta, [head | rest]} = node, acc when kind in [:def, :defp] ->
          case fun_name(head) do
            nil ->
              {node, acc}

            name ->
              span = {meta[:line], last_line(rest, meta[:line])}
              {node, Map.update(acc, name, [span], &[span | &1])}
          end

        node, acc ->
          {node, acc}
      end)

    spans
  end

  defp last_line(ast, line) do
    {_, last} =
      Macro.prewalk(ast, line || 0, fn
        {_, meta, _} = node, acc when is_list(meta) -> {node, max(acc, meta[:line] || acc)}
        node, acc -> {node, acc}
      end)

    last
  end

  defp refs_in(body, aliases, funs, seen) do
    {_, {refs, calls}} =
      Macro.prewalk(body, {[], []}, fn
        {:__aliases__, _, _} = node, {refs, calls} ->
          case expand(node, aliases) do
            nil -> {node, {refs, calls}}
            full -> {node, {[full | refs], calls}}
          end

        {name, _, args} = node, {refs, calls} when is_atom(name) and is_list(args) ->
          if Map.has_key?(funs, name),
            do: {node, {refs, [name | calls]}},
            else: {node, {refs, calls}}

        atom, {refs, calls} when is_atom(atom) ->
          case Atom.to_string(atom) do
            "Elixir." <> name ->
              {atom, {[name |> String.split(".") |> Enum.map(&String.to_atom/1) | refs], calls}}

            _ ->
              {atom, {refs, calls}}
          end

        node, acc ->
          {node, acc}
      end)

    Enum.reduce(Enum.uniq(calls), {refs, seen}, fn name, {refs, seen} ->
      if MapSet.member?(seen, name) do
        {refs, seen}
      else
        {more, seen} = refs_in(Map.fetch!(funs, name), aliases, funs, MapSet.put(seen, name))
        {more ++ refs, seen}
      end
    end)
  end

  defp expand({:__aliases__, _, [head | rest]}, aliases) when is_atom(head) do
    case Map.fetch(aliases, head) do
      {:ok, full} -> full ++ rest
      :error -> [head | rest]
    end
  end

  defp expand({:__MODULE__, _, _}, _aliases), do: nil
  defp expand(_other, _aliases), do: nil

  # -- the table ----------------------------------------------------------------

  @doc "Writes `rows` to `path` as a TSV with a header."
  def write(rows, path) do
    lines =
      for row <- rows do
        Enum.map_join(@columns, "\t", fn c -> row |> Map.fetch!(String.to_atom(c)) |> clean() end)
      end

    File.write!(path, Enum.join([Enum.join(@columns, "\t") | lines], "\n") <> "\n")
  end

  defp clean(value), do: value |> to_string() |> String.replace(~r/[\t\n]+/, " ")

  @doc "Reads a TSV `write/2` wrote."
  def read(path) do
    [header | lines] = path |> File.read!() |> String.split("\n", trim: true)
    columns = header |> String.split("\t") |> Enum.map(&String.to_atom/1)

    for line <- lines, do: columns |> Enum.zip(String.split(line, "\t")) |> Map.new()
  end

  @doc "Each outcome with its row count."
  def counts(rows),
    do: rows |> Enum.frequencies_by(&(&1.outcome |> String.split(":") |> hd())) |> Enum.sort()

  @doc "`mix tests.outcomes [--out PATH] [FILE...]`: classifies and writes the table."
  def main(argv) do
    {opts, files} = OptionParser.parse!(argv, strict: [out: :string, reaches: :boolean])
    root = File.cwd!()
    {files, classify_opts, default_out} = mode(root, files, opts[:reaches])
    rows = classify(root, files, classify_opts)
    out = opts[:out] || default_out
    write(rows, out)
    Mix.shell().info("tests.outcomes: #{length(rows)} rows in #{out}: #{inspect(counts(rows))}")
    rows
  end

  defp mode(root, files, true) do
    if !Code.ensure_loaded?(Ops.Gates.SourceRules),
      do: Code.require_file("gates/source_rules.ex", __DIR__)

    apply(Ops.Gates.SourceRules, :load, [])
    scan = if files == [], do: mechanics(:scan, [root]), else: Map.from_keys(files, [])

    {scan |> Map.keys() |> Enum.sort(), [reaches: mechanics(:tables, [root])],
     "openspec/changes/test-the-product-through-the-kit/outcomes.tsv"}
  end

  defp mode(root, files, _reaches) do
    {if(files == [], do: candidates(root), else: files), [], "outcomes.tsv"}
  end
end
