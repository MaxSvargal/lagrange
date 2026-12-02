defmodule Gatehouse.ExtensionPoints do
  @moduledoc """
  The declaration check of the extension points (`platform/FR-265`): every
  `extension_point:` doc metadata a package's compiled beams carry names its
  requirement, contributors, merge, tier, contract test and `since` version,
  and sits on a public or extension module. A product contribution to a
  point whose contract case no product test uses is reported
  (`platform/FR-267`).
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
    {points, declaration_findings(points, requirement_ids(root), modules(ebins))}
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

  @doc "The requirement ids the living specs and the open changes under `root` state."
  @spec requirement_ids(Path.t()) :: MapSet.t(String.t())
  def requirement_ids(root) do
    for pattern <- ["openspec/specs/**/spec.md", "openspec/changes/*/specs/**/spec.md"],
        path <- Path.wildcard(Path.join(root, pattern)),
        [_, id] <- Regex.scan(@requirement, File.read!(path)),
        into: MapSet.new(),
        do: id
  end

  defp modules(ebins) do
    for {_package, ebin} <- ebins,
        beam <- Path.wildcard(Path.join(ebin, "*.beam")),
        into: MapSet.new(),
        do: beam |> Path.basename(".beam") |> String.to_atom()
  end

  @doc "A finding for each field of each point that is missing, unknown or wrong."
  @spec declaration_findings([map()], MapSet.t(String.t()), MapSet.t(module())) :: [Finding.t()]
  def declaration_findings(points, ids, modules) do
    Enum.flat_map(points, fn point ->
      declaration = Map.new(point.declaration)

      point
      |> problems(declaration, ids, modules)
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
      for path <- Path.wildcard(Path.join(root, "test/**/*.{ex,exs}")),
          do: File.read!(path)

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
      for path <- Path.wildcard(Path.join(root, "lib/**/*.ex")),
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
          do: Module.concat(parts)

    defs =
      for {:def, _, [head | _]} <- statements,
          {name, args} <- [name_args(head)],
          do: {name, length(args)}

    [{behaviours, Enum.uniq(defs)} | Enum.flat_map(statements, &modules_of/1)]
  end

  defp modules_of({:__block__, _, list}), do: Enum.flat_map(list, &modules_of/1)
  defp modules_of(_other), do: []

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
    if is_atom(module) and (MapSet.member?(modules, module) or Code.ensure_loaded?(module)),
      do: [],
      else: ["`contract_test` names #{inspect(module)}, which is no module"]
  end

  defp value(:since, since, _ids, _modules) do
    if is_binary(since) and Regex.match?(~r/^\d+\.\d+$/, since),
      do: [],
      else: ["`since` must be a MAJOR.MINOR contract version"]
  end

  defp value(_field, _value, _ids, _modules), do: []
end
