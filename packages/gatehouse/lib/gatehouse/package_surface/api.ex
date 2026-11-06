defmodule Gatehouse.PackageSurface.Api do
  @window_doc 30
  @flip {"state-the-public-surface", ~D[2026-12-05]}

  @moduledoc """
  A package's committed API (`platform/FR-061`): `<package>/api.snapshot`
  holds one sorted row per public or extension module (`module M`), public
  function (`fun M.f/2`), callback (`callback M.c/1`), and DSL section, entity
  and option of any module (`dsl M section s`, `dsl M entity s.e`, `dsl M option s.e.o`),
  read from source as `Gatehouse.PackageSurface` reads it. A package with a
  `test_kit/` directory has a second listing, `test_kit.snapshot`, of the test
  code it compiles only in test (`testing/FR-928`), held to the same rules.

  The check fails when the snapshot differs from its source, and when it
  drops a row the snapshot at `HEAD` held unless the first `##` version of
  the package's `CHANGELOG.md` names it under `### Breaking`. A row another
  listing under the same `packages/` directory now holds has moved, not dropped.
  A dropped row also needs notice (`platform/FR-101`): an upgrader of a
  package beside it lists the row under `covers:`, or the source at the last
  commit #{@window_doc} days before today deprecates it and the latest
  `Removed after` date it names, there or at `HEAD`, has passed.
  Until #{Date.to_iso8601(elem(@flip, 1))}, one `<package>/*` entry naming
  `#{elem(@flip, 0)}` names the rows the commit adding it dropped, or every
  row while that commit is the one being made (`platform/FR-088`,
  `platform/FR-156`).
  """

  alias Gatehouse.Graph.References
  alias Gatehouse.PackageSurface

  @listings %{
    api: %{
      snapshot: "api.snapshot",
      dir: "lib",
      header: "# The API of this package (platform/FR-061)"
    },
    test_kit: %{
      snapshot: "test_kit.snapshot",
      dir: "test_kit",
      header: "# The test kit of this package (testing/FR-928)"
    }
  }
  @changelog "CHANGELOG.md"
  @window @window_doc
  @nameable [:public, :extension]
  @section [:Spark, :Dsl, :Section]
  @entity [:Spark, :Dsl, :Entity]

  @type listing :: :api | :test_kit

  @doc false
  @spec listings(Path.t()) :: [listing()]
  def listings(package_root) do
    for {listing, %{dir: dir}} <- Enum.sort(@listings),
        listing == :api or File.dir?(Path.join(package_root, dir)),
        do: listing
  end

  @doc false
  @spec snapshot(listing()) :: String.t()
  def snapshot(listing), do: @listings[listing].snapshot

  @doc false
  @spec rows(Path.t(), listing()) :: [String.t()]
  def rows(package_root, listing \\ :api) do
    dir = @listings[listing].dir
    files = PackageSurface.files(package_root, dir)
    tiers = files |> Enum.map(&References.tiers/1) |> Enum.reduce(%{}, &Map.merge/2)
    nameable? = &(Map.get(tiers, &1) in @nameable)

    modules = for {module, tier} <- tiers, tier in @nameable, do: "module #{inspect(module)}"

    funs =
      for {module, name, min, max} <- PackageSurface.exports(package_root, dir),
          nameable?.(module),
          arity <- min..max//1,
          do: "fun #{inspect(module)}.#{name}/#{arity}"

    declared =
      for path <- files,
          ast = PackageSurface.parse(path),
          ast != nil,
          {module, row} <- callbacks(ast, []) ++ dsl(ast) ++ declared(ast, []),
          String.starts_with?(row, "dsl ") or nameable?.(module),
          do: row

    Enum.sort(Enum.uniq(modules ++ funs ++ declared))
  end

  @doc "The snapshot of `listing` for `package_root` at its current source."
  @spec render(Path.t(), listing()) :: String.t()
  def render(package_root, listing \\ :api) do
    "#{@listings[listing].header}: `mix gatehouse.api --write` rewrites it.\n" <>
      Enum.map_join(rows(package_root, listing), "", &(&1 <> "\n"))
  end

  @doc """
  What `package_root`'s snapshot of `listing` fails on: a difference from its
  source, and each row dropped from `previous` (the snapshot at `HEAD` by
  default) that the changelog's `### Breaking` does not name on `today`.
  """
  @spec problems(Path.t(), [String.t()] | :head, listing(), Date.t()) :: [String.t()]
  def problems(package_root, previous \\ :head, listing \\ :api, today \\ Date.utc_today()) do
    snapshot = snapshot(listing)
    committed = package_root |> Path.join(snapshot) |> File.read() |> parse_rows()
    current = rows(package_root, listing)

    previous =
      if previous == :head, do: at_head(package_root, snapshot, committed), else: previous

    breaking = breaking(package_root)

    flipped =
      if flip?(breaking, Path.basename(package_root), today),
        do: flipped(package_root, snapshot, previous -- committed),
        else: MapSet.new()

    stale =
      if committed == current,
        do: [],
        else: [
          "#{snapshot} differs from the source: " <>
            Enum.join(
              Enum.map(committed -- current, &"-#{&1}") ++
                Enum.map(current -- committed, &"+#{&1}"),
              ", "
            ) <> "; run `mix gatehouse.api --write #{Path.basename(package_root)}`"
        ]

    moved =
      if previous -- committed == [],
        do: MapSet.new(),
        else: elsewhere(package_root, snapshot)

    unnamed =
      for row <- previous -- committed,
          row not in flipped,
          not named?(breaking, row),
          row not in moved,
          do:
            "#{snapshot} drops `#{row}`; name `#{short(row)}` under `### Breaking` in the first version of #{@changelog}"

    gone = for row <- previous -- committed, row not in flipped, row not in moved, do: row

    abrupt =
      gone --
        (covered(package_root) ++
           deprecated(package_root, @listings[listing].dir, gone, today))

    early =
      for row <- abrupt,
          do:
            "#{snapshot} drops `#{row}` with no notice; let an upgrader cover it " <>
              "(`covers: [#{inspect(row)}]`) or keep it `@deprecated` for #{@window} days " <>
              "and past its `Removed after` date first"

    stale ++ unnamed ++ early
  end

  # The rows the upgraders beside `package_root` say they rewrite: each
  # `covers:` list of strings in a `lib/mix/tasks/*.upgrade.ex`.
  @doc false
  @spec covered(Path.t()) :: [String.t()]
  def covered(package_root) do
    for path <- Path.wildcard(Path.join([siblings(package_root), "lib/mix/tasks/*.upgrade.ex"])),
        ast = PackageSurface.parse(path),
        ast != nil,
        row <- covers(ast),
        uniq: true,
        do: row
  end

  defp siblings(package_root) do
    root = Path.expand(package_root)
    packages = Path.dirname(root)
    if Path.basename(packages) == "packages", do: Path.join(packages, "*"), else: root
  end

  defp covers(ast) do
    {_, rows} =
      Macro.prewalk(ast, [], fn
        {:covers, list} = node, acc when is_list(list) ->
          {node, acc ++ Enum.filter(list, &is_binary/1)}

        node, acc ->
          {node, acc}
      end)

    rows
  end

  defp deprecated(_package_root, _dir, [], _today), do: []

  defp deprecated(package_root, dir, rows, today) do
    before = today |> Date.add(-@window) |> Date.to_iso8601()

    with {:ok, commit} <-
           git(package_root, ["rev-list", "-1", "--before=#{before}T23:59:59Z", "HEAD"]),
         commit when commit != "" <- String.trim(commit) do
      aged = deprecations(package_root, dir, commit)
      latest = deprecations(package_root, dir, "HEAD")

      Enum.filter(rows, fn row ->
        subject = subject(row)
        Map.has_key?(aged, subject) and passed?([aged[subject], latest[subject]], today)
      end)
    else
      _ -> []
    end
  end

  defp deprecations(package_root, dir, commit) do
    case git(package_root, ["grep", "-l", "deprecated", commit, "--", dir]) do
      {:ok, hits} ->
        for hit <- String.split(hits, "\n", trim: true),
            [_, file] = String.split(hit, ":", parts: 2),
            {:ok, source} <- [show(package_root, commit, file)],
            reduce: %{},
            do: (dates -> Map.merge(dates, Gatehouse.Deprecations.dates(source)))

      :error ->
        %{}
    end
  end

  defp passed?(dates, today),
    do: Enum.all?(dates, &(is_nil(&1) or Date.compare(today, &1) == :gt))

  defp subject("module " <> module), do: module
  defp subject("fun " <> mfa), do: mfa
  defp subject(_row), do: nil

  defp parse_rows({:ok, text}),
    do: text |> String.split("\n", trim: true) |> Enum.reject(&String.starts_with?(&1, "#"))

  defp parse_rows({:error, _}), do: []

  defp elsewhere(package_root, snapshot) do
    root = Path.expand(package_root)
    packages = Path.dirname(root)
    own = Path.join(root, snapshot)
    names = for {_, %{snapshot: name}} <- @listings, do: name

    if Path.basename(packages) == "packages" do
      for name <- names,
          path <- Path.wildcard(Path.join([packages, "*", name])),
          path != own,
          row <- parse_rows(File.read(path)),
          into: MapSet.new(),
          do: row
    else
      MapSet.new()
    end
  end

  defp at_head(package_root, snapshot, fallback) do
    case show(package_root, "HEAD", snapshot) do
      {:ok, text} -> parse_rows({:ok, text})
      :error -> fallback
    end
  end

  defp breaking(package_root) do
    with {:ok, text} <- File.read(Path.join(package_root, @changelog)),
         [_, version | _] <- Regex.split(~r/^## /m, text),
         [_, section | _] <- Regex.split(~r/^### Breaking\s*$/m, version) do
      ~r/^###? /m |> Regex.split(section) |> hd()
    else
      _ -> ""
    end
  end

  defp flip?(breaking, package, today) do
    {change, until} = @flip

    Date.compare(today, until) != :gt and String.contains?(breaking, "`#{package}/*`") and
      String.contains?(breaking, change)
  end

  defp flipped(package_root, snapshot, dropped) do
    needle = "`#{Path.basename(package_root)}/*`"

    case adding_commit(package_root, needle) do
      nil ->
        MapSet.new(dropped)

      commit ->
        MapSet.new(
          snapshot_at(package_root, snapshot, commit <> "^") --
            snapshot_at(package_root, snapshot, commit)
        )
    end
  end

  defp adding_commit(package_root, needle) do
    case git(package_root, ["log", "-S", needle, "--format=%H", "--", @changelog]) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.find(fn commit ->
          case show(package_root, commit, @changelog) do
            {:ok, changelog} -> String.contains?(changelog, needle)
            :error -> false
          end
        end)

      :error ->
        nil
    end
  end

  defp snapshot_at(package_root, snapshot, ref),
    do: parse_rows(with(:error <- show(package_root, ref, snapshot), do: {:error, :absent}))

  defp show(package_root, ref, file), do: git(package_root, ["show", "#{ref}:./#{file}"])

  defp git(package_root, args) do
    case System.cmd("git", args, cd: package_root, stderr_to_stdout: true) do
      {text, 0} -> {:ok, text}
      _ -> :error
    end
  end

  defp named?(breaking, row),
    do: Regex.match?(~r/(?<!\w)#{Regex.escape(short(row))}(?![\w\/])/, breaking)

  defp short("module " <> module), do: module
  defp short("event " <> event), do: event
  defp short("task " <> task), do: task
  defp short(row), do: row |> String.split(" ") |> List.last() |> String.split(".") |> List.last()

  defp callbacks({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix) do
    if Enum.all?(parts, &is_atom/1) do
      module = Module.concat(prefix ++ parts)
      own = for {:@, _, [{:callback, _, [spec]}]} <- statements(body), do: callback(module, spec)
      own ++ callbacks(statements(body), prefix ++ parts)
    else
      []
    end
  end

  defp callbacks({:quote, _, _}, _prefix), do: []
  defp callbacks({_, _, args}, prefix) when is_list(args), do: callbacks(args, prefix)
  defp callbacks(list, prefix) when is_list(list), do: Enum.flat_map(list, &callbacks(&1, prefix))
  defp callbacks(_leaf, _prefix), do: []

  defp declared({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix) do
    if Enum.all?(parts, &is_atom/1) do
      module = Module.concat(prefix ++ parts)
      own = statements(body)

      events =
        for {:def, _, [{:events, _, args}, [do: events]]} <- own,
            args in [nil, []],
            event <- evaluate(events, PackageSurface.attributes(body)),
            do: {module, "event #{inspect(event)}"}

      task =
        if match?(["Mix", "Tasks" | _], Module.split(module)) and
             Enum.any?(own, &match?({:@, _, [{:shortdoc, _, _}]}, &1)),
           do: [{module, "task #{Mix.Task.task_name(module)}"}],
           else: []

      events ++ task ++ declared(own, prefix ++ parts)
    else
      []
    end
  end

  defp declared({:quote, _, _}, _prefix), do: []
  defp declared({_, _, args}, prefix) when is_list(args), do: declared(args, prefix)
  defp declared({left, right}, prefix), do: declared([left, right], prefix)
  defp declared(list, prefix) when is_list(list), do: Enum.flat_map(list, &declared(&1, prefix))
  defp declared(_leaf, _prefix), do: []

  # Reads the list `events/0` returns without running it: atoms, lists, `++`,
  # `@attribute`, `var = ...`, `for` and `Enum.map`/`flat_map` over lists.
  # Anything else drops the body.
  defp evaluate(ast, attributes) do
    case value(ast, %{attributes: attributes}) do
      {:ok, events} when is_list(events) ->
        if Enum.all?(events, &(is_list(&1) and Enum.all?(&1, fn part -> is_atom(part) end))),
          do: events,
          else: []

      _other ->
        []
    end
  end

  defp value(atom, _binding) when is_atom(atom), do: {:ok, atom}
  defp value([], _binding), do: {:ok, []}

  defp value([{:|, _, [head, tail]}], binding) do
    with {:ok, head} <- value(head, binding),
         {:ok, tail} when is_list(tail) <- value(tail, binding),
         do: {:ok, [head | tail]}
  end

  defp value([head | tail], binding) do
    with {:ok, head} <- value(head, binding),
         {:ok, tail} <- value(tail, binding),
         do: {:ok, [head | tail]}
  end

  defp value({:++, _, [left, right]}, binding) do
    with {:ok, left} when is_list(left) <- value(left, binding),
         {:ok, right} when is_list(right) <- value(right, binding),
         do: {:ok, left ++ right}
  end

  defp value({:@, _, [{name, _, context}]}, binding) when is_atom(context) do
    case Map.fetch(binding.attributes, name) do
      {:ok, ast} -> value(ast, binding)
      :error -> :error
    end
  end

  defp value({:__block__, _, [_ | _] = exprs}, binding), do: block(exprs, binding)

  defp value({:for, _, args}, binding) when is_list(args) do
    case Enum.split(args, -1) do
      {generators, [[do: body]]} -> comprehend(generators, body, binding)
      _other -> :error
    end
  end

  defp value({{:., _, [{:__aliases__, _, [:Enum]}, map]}, _, [source, fun]}, binding)
       when map in [:map, :flat_map] do
    with {:ok, items} when is_list(items) <- value(source, binding) do
      Enum.reduce_while(items, {:ok, []}, fn item, {:ok, acc} ->
        case apply_fun(fun, item, binding) do
          {:ok, result} when map == :map -> {:cont, {:ok, acc ++ [result]}}
          {:ok, result} when is_list(result) -> {:cont, {:ok, acc ++ result}}
          _error -> {:halt, :error}
        end
      end)
    else
      _other -> :error
    end
  end

  defp value({:&, _, [1]}, binding), do: Map.fetch(binding, {:capture, 1})

  defp value({name, _, context}, binding) when is_atom(name) and is_atom(context) do
    with {:ok, bound} <- Map.fetch(binding, {:var, name}), do: {:ok, bound}
  end

  defp value(_other, _binding), do: :error

  defp block([last], binding), do: value(last, binding)

  defp block([{:=, _, [{name, _, context}, expr]} | rest], binding)
       when is_atom(name) and is_atom(context) do
    with {:ok, bound} <- value(expr, binding),
         do: block(rest, Map.put(binding, {:var, name}, bound))
  end

  defp block(_exprs, _binding), do: :error

  defp apply_fun({:&, _, [body]}, item, binding),
    do: value(body, Map.put(binding, {:capture, 1}, item))

  defp apply_fun({:fn, _, [{:->, _, [[{name, _, context}], body]}]}, item, binding)
       when is_atom(name) and is_atom(context),
       do: value(body, Map.put(binding, {:var, name}, item))

  defp apply_fun(_fun, _item, _binding), do: :error

  defp comprehend([], body, binding) do
    with {:ok, item} <- value(body, binding), do: {:ok, [item]}
  end

  defp comprehend([{:<-, _, [{name, _, context}, source]} | rest], body, binding)
       when is_atom(name) and is_atom(context) do
    with {:ok, items} when is_list(items) <- value(source, binding) do
      Enum.reduce_while(items, {:ok, []}, fn item, {:ok, acc} ->
        case comprehend(rest, body, Map.put(binding, {:var, name}, item)) do
          {:ok, more} -> {:cont, {:ok, acc ++ more}}
          _error -> {:halt, :error}
        end
      end)
    else
      _other -> :error
    end
  end

  defp comprehend(_generators, _body, _binding), do: :error

  defp callback(module, {:when, _, [spec | _]}), do: callback(module, spec)

  defp callback(module, {:"::", _, [head, _]}) do
    {name, _min, max} = PackageSurface.signature(head)
    {module, "callback #{inspect(module)}.#{name}/#{max}"}
  end

  defp statements({:__block__, _, list}), do: list
  defp statements(single), do: [single]

  defp dsl(ast) do
    attributes = PackageSurface.attributes(ast)
    aliases = PackageSurface.aliases(ast)

    case top_module(ast) do
      nil ->
        []

      module ->
        for struct <- structs(ast, aliases, @section),
            row <- section_rows(struct, attributes, aliases),
            do: {module, "dsl #{inspect(module)} #{row}"}
    end
  end

  defp top_module({:defmodule, _, [{:__aliases__, _, parts}, _]}) do
    if Enum.all?(parts, &is_atom/1), do: Module.concat(parts)
  end

  defp top_module({:__block__, _, [first | _]}), do: top_module(first)
  defp top_module(_ast), do: nil

  defp structs(ast, aliases, kind) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:%, _, [{:__aliases__, _, parts}, {:%{}, _, fields}]} = node, acc ->
          if PackageSurface.resolve(parts, aliases) == kind and Keyword.keyword?(fields),
            do: {node, [fields | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp section_rows(fields, attributes, aliases) do
    case fields[:name] do
      name when is_atom(name) and not is_nil(name) ->
        path = Atom.to_string(name)

        ["section #{path}"] ++
          option_rows(path, fields, attributes) ++
          Enum.flat_map(
            entities(fields[:entities], attributes, aliases),
            &entity_rows(&1, path, attributes, aliases)
          )

      _ ->
        []
    end
  end

  defp entity_rows(fields, parent, attributes, aliases) do
    case fields[:name] do
      name when is_atom(name) and not is_nil(name) ->
        path = "#{parent}.#{name}"
        nested = for {_key, list} <- List.wrap(keyword(fields[:entities])), do: list

        ["entity #{path}"] ++
          option_rows(path, fields, attributes) ++
          Enum.flat_map(nested, fn list ->
            list
            |> entities(attributes, aliases)
            |> Enum.flat_map(&entity_rows(&1, path, attributes, aliases))
          end)

      _ ->
        []
    end
  end

  defp option_rows(path, fields, attributes) do
    for {name, _opts} <- PackageSurface.schema_entries(fields[:schema] || [], attributes),
        do: "option #{path}.#{name}"
  end

  defp entities(list, attributes, aliases) do
    for ref <- List.wrap(resolve_attribute(list, attributes)),
        fields <- entity_fields(resolve_attribute(ref, attributes), aliases),
        do: fields
  end

  defp entity_fields({:%, _, [{:__aliases__, _, parts}, {:%{}, _, fields}]}, aliases) do
    if PackageSurface.resolve(parts, aliases) == @entity and Keyword.keyword?(fields),
      do: [fields],
      else: []
  end

  defp entity_fields(_other, _aliases), do: []

  defp keyword(value) when is_list(value), do: if(Keyword.keyword?(value), do: value, else: [])
  defp keyword(_value), do: []

  defp resolve_attribute({:@, _, [{name, _, context}]}, attributes) when is_atom(context),
    do: Map.get(attributes, name)

  defp resolve_attribute(value, _attributes), do: value
end
