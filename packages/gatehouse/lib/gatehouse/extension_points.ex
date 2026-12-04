defmodule Gatehouse.ExtensionPoints do
  @moduledoc """
  The declaration check of the extension points (`platform/FR-265`): every
  `extension_point:` doc metadata a package's compiled beams carry names its
  requirement, contributors, merge, tier, contract test and `since` version,
  and sits on a public or extension module. A product contribution to a
  point whose contract case no product test uses is reported
  (`platform/FR-267`). The contract's lifecycle (`platform/FR-269`): a point
  added since the base raises the minor contract version, a removed one the
  major, whose `Breaking` changelog entry names it with an `Affects:` line,
  and a deprecated point names its replacement, a removal date and the open
  change task that removes it.
  """
  @moduledoc tier: :internal
  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.Graph.{References, Surface}
  alias Gatehouse.PackageSurface.Callers

  @fields [:id, :contributors, :merge, :tier, :contract_test, :since]
  @optional [:key, :override, :deprecated]
  @contributors [:product, :package, :host]
  @merges [:append, :merge, :single]
  @requirement ~r/^###\s+Requirement:\s+`([a-z0-9-]+\/FR-\d+)`/m

  @impl true
  def findings(root) do
    {points, declared} = declared(root)
    deps = for package <- Surface.packages(), ebin = Callers.ebin(package), do: {package, ebin}
    declared ++ contribution_findings(root, Enum.uniq(points ++ read(deps)))
  end

  defp declared(root) do
    packages = Surface.packages(Path.wildcard(Path.join(root, "packages/*")))
    ebins = for package <- packages, ebin = Callers.ebin(package), do: {package, ebin}
    points = read(ebins)
    found = declaration_findings(points, requirement_ids(root), modules(ebins), open_tasks(root))
    {points, found ++ contract_findings(root, points)}
  end

  @doc "Prints the declaration findings of the packages under `root` and raises when there is one."
  @spec main(Path.t()) :: :ok
  def main(root) do
    case elem(declared(root), 1) do
      [] ->
        Mix.shell().info("extension points: every declaration is whole")

      found ->
        Enum.each(found, &Mix.shell().error(Finding.describe(&1)))
        Mix.raise("extension points (platform/FR-265): #{length(found)} declarations refused")
    end
  end

  @doc "The points the beams of each `{package, ebin}` declare, each with its `package`."
  @spec read([{Path.t(), Path.t()}]) :: [map()]
  def read(ebins) do
    for {package, ebin} <- ebins,
        beam <- ebin |> Path.join("*.beam") |> Path.wildcard() |> Enum.sort(),
        point <- References.extension_points(beam),
        do: Map.put(point, :package, Path.basename(package))
  end

  @spec_globs ["openspec/specs/**/spec.md", "openspec/changes/*/specs/**/spec.md"]

  @doc "The requirement ids the living specs and the open changes under `root` state."
  @spec requirement_ids(Path.t()) :: MapSet.t(String.t())
  def requirement_ids(root) do
    for rel <- Gatehouse.SourceRules.listed(root, @spec_globs, excluded: true),
        [_, id] <- Regex.scan(@requirement, File.read!(Path.join(root, rel))),
        into: MapSet.new(),
        do: id
  end

  defp modules(ebins) do
    for {_package, ebin} <- ebins,
        beam <- Path.wildcard(Path.join(ebin, "*.beam")),
        into: MapSet.new(),
        do: Path.basename(beam, ".beam")
  end

  @doc "A finding for each field of each point that is missing, unknown or wrong."
  @spec declaration_findings(
          [map()],
          MapSet.t(String.t()),
          MapSet.t(String.t()),
          MapSet.t(String.t()) | nil
        ) :: [Finding.t()]
  def declaration_findings(points, ids, modules, tasks \\ nil) do
    Enum.flat_map(points, fn point ->
      declaration = Map.new(point.declaration)

      point
      |> problems(declaration, ids, modules)
      |> Kernel.++(deprecation(declaration[:deprecated], tasks))
      |> Enum.map(
        &%Finding{
          rule: "extension_points",
          file: point.package,
          message: "#{label(point)}: #{&1}"
        }
      )
    end)
  end

  @doc """
  A finding for each contribution the product at `root` makes to one of
  `points` that no test under `root/test` proves: a test proves it when it
  calls the point's `contract_test` module and names the point by its
  callback, key or id. A contribution is a `lib` module implementing a
  point's callback under `@behaviour`, or a `.gatehouse.exs` key a point
  reads.
  """
  @spec contribution_findings(Path.t(), [map()]) :: [Finding.t()]
  def contribution_findings(root, points) do
    tests =
      for rel <- Gatehouse.SourceRules.listed(root, "test/**/*.{ex,exs}", excluded: true),
          do: File.read!(Path.join(root, rel))

    for {point, where} <- contributions(root, points),
        not Enum.any?(tests, &proves?(&1, point)) do
      %Finding{
        rule: "extension_points",
        file: where,
        message:
          "#{label(point)}: this contribution has no contract test; " <>
            "run #{inspect(point.declaration[:contract_test])} with it in a test"
      }
    end
  end

  defp contributions(root, points) do
    callbacks =
      for %{kind: :callback} = p <- points, into: %{}, do: {{p.module, p.name, p.arity}, p}

    keys = for p <- points, p.declaration[:key], do: p

    from_lib =
      for rel <- Gatehouse.SourceRules.listed(root, "lib/**/*.ex", excluded: true),
          path = Path.join(root, rel),
          {behaviours, defs} <- implementations(path),
          behaviour <- behaviours,
          {name, arity} <- defs,
          point = callbacks[{behaviour, name, arity}],
          do: {point, Path.relative_to(path, root)}

    from_settings =
      for key <- settings_keys(root),
          point <- keys,
          point.module == Gatehouse.Config and point.declaration[:key] == key,
          do: {point, ".gatehouse.exs"}

    from_lib ++ from_settings
  end

  defp implementations(path) do
    path |> File.read!() |> Code.string_to_quoted!() |> modules_of()
  end

  defp modules_of({:defmodule, _, [_name, [do: body]]}) do
    statements = statements(body)

    behaviours =
      for {:@, _, [{:behaviour, _, [{:__aliases__, _, parts}]}]} <- statements,
          module = existing(parts),
          module != nil,
          do: module

    defs =
      for {:def, _, [head | _]} <- statements,
          {name, args} <- [name_args(head)],
          do: {name, length(args)}

    [{behaviours, Enum.uniq(defs)} | Enum.flat_map(statements, &modules_of/1)]
  end

  defp modules_of({:__block__, _, list}), do: Enum.flat_map(list, &modules_of/1)
  defp modules_of(_other), do: []

  defp existing(parts) do
    Module.safe_concat(parts)
  rescue
    ArgumentError -> nil
  end

  defp name_args({:when, _, [head | _]}), do: name_args(head)
  defp name_args({name, _, args}) when is_atom(name), do: {name, List.wrap(args)}
  defp name_args(_head), do: {nil, []}

  defp statements({:__block__, _, list}), do: list
  defp statements(single), do: [single]

  defp settings_keys(root) do
    with {:ok, text} <- File.read(Path.join(root, ".gatehouse.exs")),
         {:ok, list} when is_list(list) <- Code.string_to_quoted(text) do
      for {key, _} when is_atom(key) <- list, do: key
    else
      _ -> []
    end
  end

  defp proves?(text, point) do
    case point.declaration[:contract_test] do
      nil ->
        false

      module ->
        String.contains?(text, inspect(module)) and
          Enum.any?(point_names(point), &String.contains?(text, &1))
    end
  end

  defp point_names(point) do
    Enum.reject(
      [
        ":#{point.name}",
        point.declaration[:key] && ":#{point.declaration[:key]}",
        point.declaration[:id]
      ],
      &is_nil/1
    )
  end

  @doc "`Module.name/arity` of a point, and the key it reads when it names one."
  @spec label(map()) :: String.t()
  def label(point) do
    at = "#{inspect(point.module)}.#{point.name}/#{point.arity}"

    case point.declaration[:key] do
      nil -> at
      key -> "#{at} key #{inspect(key)}"
    end
  end

  defp problems(point, declaration, ids, modules) do
    missing = for field <- @fields, not Map.has_key?(declaration, field), do: "lacks `#{field}`"

    unknown =
      for field <- Map.keys(declaration),
          field not in (@fields ++ @optional),
          do: "has the unknown field `#{field}`"

    tier =
      if point.module_tier not in [:public, :extension],
        do: [
          "#{inspect(point.module)} is #{point.module_tier}; the point's module must be public or extension tier"
        ],
        else: []

    missing ++ unknown ++ tier ++ values(declaration, ids, modules)
  end

  defp values(declaration, ids, modules) do
    Enum.flat_map(declaration, fn {field, value} -> value(field, value, ids, modules) end)
  end

  defp value(:id, id, ids, _modules) do
    if is_binary(id) and MapSet.member?(ids, id),
      do: [],
      else: ["`id` names #{id}, which no living spec or open change holds"]
  end

  defp value(:contributors, contributors, _ids, _modules) do
    if is_list(contributors) and contributors != [] and
         Enum.all?(contributors, &(&1 in @contributors)),
       do: [],
       else: ["`contributors` must be a non-empty list of #{inspect(@contributors)}"]
  end

  defp value(:merge, merge, _ids, _modules) when merge in @merges, do: []
  defp value(:merge, _merge, _ids, _modules), do: ["`merge` must be one of #{inspect(@merges)}"]

  defp value(:tier, tier, _ids, _modules) when tier in [:public, :extension], do: []
  defp value(:tier, _tier, _ids, _modules), do: ["`tier` must be :public or :extension"]

  defp value(:contract_test, module, _ids, modules) do
    if is_atom(module) and
         (MapSet.member?(modules, Atom.to_string(module)) or Code.ensure_loaded?(module)),
       do: [],
       else: ["`contract_test` names #{inspect(module)}, which is no module"]
  end

  defp value(:since, since, _ids, _modules) do
    if is_binary(since) and Regex.match?(~r/^\d+\.\d+$/, since),
      do: [],
      else: ["`since` must be a MAJOR.MINOR contract version"]
  end

  defp value(_field, _value, _ids, _modules), do: []

  defp deprecation(nil, _tasks), do: []

  defp deprecation(deprecated, tasks) when is_list(deprecated) or is_map(deprecated) do
    deprecated = Map.new(deprecated)

    replacement =
      if present?(deprecated[:replacement]),
        do: [],
        else: ["`deprecated` lacks `replacement`, the point that replaces it"]

    removal =
      case deprecated[:removal] && Date.from_iso8601(to_string(deprecated[:removal])) do
        {:ok, _date} -> []
        nil -> ["`deprecated` lacks `removal`, the date its shim goes"]
        _invalid -> ["`deprecated` `removal` must be a YYYY-MM-DD date"]
      end

    task =
      case deprecated[:removal_task] do
        task when not is_binary(task) or task == "" ->
          ["`deprecated` lacks `removal_task`, the open change task that removes it"]

        task ->
          if tasks == nil or MapSet.member?(tasks, task),
            do: [],
            else: [
              "`deprecated` names the removal task #{task}, which no open change holds; " <>
                "name an open task as `<change> <task id>`"
            ]
      end

    replacement ++ removal ++ task
  end

  defp deprecation(_deprecated, _tasks), do: ["`deprecated` must be a keyword list"]

  defp present?(value), do: is_binary(value) and value != ""

  @doc "Each unchecked task of the open changes under `root`, as `<change> <task id>`."
  @spec open_tasks(Path.t()) :: MapSet.t(String.t())
  def open_tasks(root) do
    for path <- Path.wildcard(Path.join(root, "openspec/changes/*/tasks.md")),
        change = path |> Path.dirname() |> Path.basename(),
        [_, id] <- Regex.scan(~r/^\s*- \[ \] (\d+(?:\.\d+)*)\b/m, File.read!(path)),
        into: MapSet.new(),
        do: "#{change} #{id}"
  end

  @contract "packages/lagrange_resource/lib/lagrange/extension.ex"
  @changelog "packages/lagrange_resource/CHANGELOG.md"

  defp contract_findings(root, points) do
    base =
      case Gatehouse.Bookkeeping.AtBase.tree(root) do
        {:ok, dir} -> %{version: contract_version(dir), labels: source_labels(dir)}
        :none -> :none
      end

    changelog =
      case File.read(Path.join(root, @changelog)) do
        {:ok, text} -> text
        {:error, _} -> ""
      end

    version_findings(points, contract_version(root), base, changelog)
  end

  @doc "The extension contract version `@contract_version` states in the tree at `root`, or nil."
  @spec contract_version(Path.t()) :: String.t() | nil
  def contract_version(root) do
    with {:ok, text} <- File.read(Path.join(root, @contract)),
         [_, version] <- Regex.run(~r/@contract_version "(\d+\.\d+)"/, text) do
      version
    else
      _ -> nil
    end
  end

  @doc """
  The lifecycle findings of `points` against the contract `version`
  (`platform/FR-269`): `base` is `:none` or the base's `%{version:, labels:}`,
  its labels `Module.name/arity`; `changelog` is lagrange_resource's
  changelog. A point added since the base needs a raised version, a removed
  one a raised major and a `Breaking` entry naming it with `Affects:`, and no
  point's `since` passes the version. A base with no version starts the
  contract and compares nothing.
  """
  @spec version_findings([map()], String.t() | nil, :none | map(), String.t()) :: [Finding.t()]
  def version_findings(_points, nil, _base, _changelog), do: []

  def version_findings(points, version, base, changelog) do
    current = parse_version(version)
    since(points, version, current) ++ against_base(points, version, current, base, changelog)
  end

  defp since(points, version, current) do
    for point <- points,
        since = point.declaration[:since],
        is_binary(since) and Regex.match?(~r/^\d+\.\d+$/, since),
        parse_version(since) > current do
      contract_finding(
        point.package,
        point,
        "`since` #{since} is past the contract version #{version}"
      )
    end
  end

  defp against_base(_points, _version, _current, :none, _changelog), do: []
  defp against_base(_points, _version, _current, %{version: nil}, _changelog), do: []

  defp against_base(points, version, current, base, changelog) do
    {major, minor} = was = parse_version(base.version)
    labels = MapSet.new(points, &at/1)
    added = Enum.reject(points, &MapSet.member?(base.labels, at(&1)))
    removed = base.labels |> MapSet.difference(labels) |> Enum.sort()
    write = if removed == [], do: "#{major}.#{minor + 1}", else: "#{major + 1}.0"
    entries = breaking_entries(changelog)

    added_findings =
      for point <- added, current <= was do
        contract_finding(
          point.package,
          point,
          "the point is new since the base and the contract version is still #{version}; " <>
            "write #{write} in `@contract_version` of Lagrange.Extension"
        )
      end

    removed_findings =
      for label <- removed do
        cond do
          elem(current, 0) <= major ->
            "#{label}: the point is gone since the base and the contract version is still #{version}; " <>
              "a removal raises the major version: write #{write} in `@contract_version`"

          not Enum.any?(
            entries,
            &(String.contains?(&1, label) and String.contains?(&1, "Affects:"))
          ) ->
            "#{label}: the point is gone in contract #{version}; its `Breaking` changelog entry " <>
              "names it with an `Affects:` line naming each product that contributes to it, or `none known`"

          true ->
            nil
        end
      end

    added_findings ++
      for message <- removed_findings,
          message,
          do: %Finding{rule: "extension_points", file: @changelog, message: message}
  end

  defp contract_finding(package, point, message),
    do: %Finding{rule: "extension_points", file: package, message: "#{label(point)}: #{message}"}

  defp at(point), do: "#{inspect(point.module)}.#{point.name}/#{point.arity}"

  defp parse_version(version) do
    [major, minor] = version |> String.split(".") |> Enum.map(&String.to_integer/1)
    {major, minor}
  end

  defp breaking_entries(changelog) do
    unreleased =
      case String.split(changelog, ~r/^## Unreleased\s*$/m, parts: 2) do
        [_, rest] -> rest |> String.split(~r/^## /m, parts: 2) |> hd()
        _ -> ""
      end

    case String.split(unreleased, ~r/^### Breaking\s*$/m, parts: 2) do
      [_, rest] ->
        rest
        |> String.split(~r/^#/m, parts: 2)
        |> hd()
        |> String.split(~r/^- /m, trim: true)

      _ ->
        []
    end
  end

  @doc """
  The `Module.name/arity` of each point the sources under `root/packages`
  declare: an `@doc extension_point:` and the `@callback` or `def` after it.
  It reads a base tree, which has no compiled beams.
  """
  @spec source_labels(Path.t()) :: MapSet.t(String.t())
  def source_labels(root) do
    for rel <- Gatehouse.SourceRules.listed(root, "packages/*/lib/**/*.ex", excluded: true),
        text = File.read!(Path.join(root, rel)),
        String.contains?(text, "extension_point:"),
        {:ok, ast} <- [Code.string_to_quoted(text)],
        label <- declared_in(ast, nil),
        into: MapSet.new(),
        do: label
  end

  defp declared_in({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, parent)
       when is_list(parts) do
    name = Enum.map_join(parts, ".", &to_string/1)
    module = if parent, do: parent <> "." <> name, else: name
    walk(statements(body), module, false)
  end

  defp declared_in({:__block__, _, list}, parent),
    do: Enum.flat_map(list, &declared_in(&1, parent))

  defp declared_in(_other, _parent), do: []

  defp walk([], _module, _pending), do: []

  defp walk([statement | rest], module, pending) do
    case statement do
      {:@, _, [{:doc, _, [doc]}]} when is_list(doc) ->
        walk(rest, module, Keyword.keyword?(doc) and Keyword.has_key?(doc, :extension_point))

      {:@, _, [{:callback, _, [{:"::", _, [head, _]}]}]} when pending ->
        labelled(head, module) ++ walk(rest, module, false)

      {kind, _, [head | _]} when pending and kind in [:def, :defmacro] ->
        labelled(head, module) ++ walk(rest, module, false)

      {:defmodule, _, _} ->
        declared_in(statement, module) ++ walk(rest, module, pending)

      _other ->
        walk(rest, module, pending)
    end
  end

  defp labelled(head, module) do
    case name_args(head) do
      {nil, _} -> []
      {name, args} -> ["#{module}.#{name}/#{length(args)}"]
    end
  end
end
