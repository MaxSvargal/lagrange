defmodule Gatehouse.PackageSurface.Api do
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
  Until #{Date.to_iso8601(elem(@flip, 1))}, one `<package>/*` entry naming
  `#{elem(@flip, 0)}` names every row (`platform/FR-088`).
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
          {module, row} <- callbacks(ast, []) ++ dsl(ast),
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
    flip? = flip?(breaking, Path.basename(package_root), today)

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
          not flip?,
          not named?(breaking, row),
          row not in moved,
          do:
            "#{snapshot} drops `#{row}`; name `#{short(row)}` under `### Breaking` in the first version of #{@changelog}"

    stale ++ unnamed
  end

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
    case System.cmd("git", ["show", "HEAD:./" <> snapshot],
           cd: package_root,
           stderr_to_stdout: true
         ) do
      {text, 0} -> parse_rows({:ok, text})
      _ -> fallback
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

  defp named?(breaking, row),
    do: Regex.match?(~r/(?<!\w)#{Regex.escape(short(row))}(?![\w\/])/, breaking)

  defp short("module " <> module), do: module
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
