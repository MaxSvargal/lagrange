defmodule Gatehouse.ExtensionPoints do
  @moduledoc """
  The declaration check of the extension points (`platform/FR-265`): every
  `extension_point:` doc metadata a package's compiled beams carry names its
  requirement, contributors, merge, tier, contract test and `since` version,
  and sits on a public or extension module.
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
    packages = Surface.packages(Path.wildcard(Path.join(root, "packages/*")))
    ebins = for package <- packages, ebin = Callers.ebin(package), do: {package, ebin}
    points = read(ebins)
    declaration_findings(points, requirement_ids(root), modules(ebins))
  end

  @doc "Prints the findings of `findings/1` for `root` and raises when there is one."
  @spec main(Path.t()) :: :ok
  def main(root) do
    case findings(root) do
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
