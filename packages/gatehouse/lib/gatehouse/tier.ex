defmodule Gatehouse.Tier do
  @moduledoc """
  A product's references to framework modules that are neither public nor
  extension tier, held under a committed ceiling (`testing/FR-293`).

  The framework is every resolved dependency holding an `api.snapshot`,
  read where the product's build finds it; the product is every `.ex` and
  `.exs` file under the root that git tracks or does not ignore. A module is
  new when the files at `HEAD` do not name it.
  """

  alias Gatehouse.ExtensionPoints
  alias Gatehouse.Graph.{References, Surface}
  alias Gatehouse.PackageSurface.Callers

  @published [:public, :extension]

  @type framework :: {%{module() => atom()}, [module()]}

  @doc "The tier of each module the `lib` of `packages` defines, and their root namespaces."
  @spec framework([Path.t()]) :: framework()
  def framework(packages \\ Surface.packages()) do
    tiers =
      for package <- packages,
          path <- source_files(package),
          {module, tier} <- References.tiers(path),
          into: %{},
          do: {module, tier}

    {tiers, tiers |> Map.keys() |> Surface.namespaces()}
  end

  @doc false
  @spec surface_report([Path.t()]) :: String.t()
  def surface_report(packages \\ Surface.packages()) do
    Enum.map_join(packages, "\n", fn package ->
      {tiers, _namespaces} = framework([package])
      published = for {module, tier} <- Enum.sort(tiers), tier in @published, do: {module, tier}

      Enum.join(
        [
          Path.basename(package)
          | Enum.map(published, fn {m, tier} -> "  #{inspect(m)}  #{tier}" end)
        ],
        "\n"
      )
    end)
  end

  @doc "Each `{module, file}` where a product file under `root` names an internal framework module."
  @spec references(Path.t(), framework()) :: [{module(), String.t()}]
  def references(root, {tiers, namespaces}),
    do: named(root, namespaces, &(is_map_key(tiers, &1) and tiers[&1] not in @published))

  @doc false
  @spec consumers_report(Path.t(), [Path.t()]) :: String.t()
  def consumers_report(root, packages \\ Surface.packages()) do
    by_module = root |> consumers(packages) |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

    lines =
      for {module, files} <- Enum.sort(by_module) do
        Enum.join([inspect(module) | Enum.map(files, &"  #{&1}")], "\n")
      end

    Enum.join(lines ++ ["#{map_size(by_module)} untagged framework modules named"], "\n")
  end

  @doc """
  One row for each extension point the compiled `packages` declare
  (`platform/FR-268`), read from their beams' doc metadata.
  """
  @spec points([Path.t()]) :: [map()]
  def points(packages \\ Surface.packages()) do
    ebins = for package <- packages, ebin = Callers.ebin(package), do: {package, ebin}

    for point <- ExtensionPoints.read(ebins) do
      declaration = Map.new(point.declaration)

      %{
        package: point.package,
        point: ExtensionPoints.label(point),
        id: declaration[:id],
        contributors: declaration[:contributors],
        merge: declaration[:merge],
        override: declaration[:override],
        tier: declaration[:tier],
        contract_test: declaration[:contract_test] && inspect(declaration[:contract_test]),
        since: declaration[:since],
        deprecated: deprecated(declaration[:deprecated])
      }
    end
  end

  defp deprecated(nil), do: nil
  defp deprecated(list) when is_list(list), do: Map.new(list, fn {k, v} -> {k, text(v)} end)
  defp deprecated(other), do: %{replacement: text(other)}

  defp text(value) when is_binary(value), do: value
  defp text(value), do: inspect(value)

  @doc false
  @spec points_report(Path.t(), keyword()) :: {String.t(), String.t()}
  def points_report(root, opts \\ []) do
    titles = titles(root)

    rows =
      opts
      |> Keyword.get_lazy(:packages, &Surface.packages/0)
      |> points()
      |> Enum.filter(&holds?(&1, titles, opts[:search]))

    version = "extension contract #{Keyword.get_lazy(opts, :version, &contract_version/0)}"

    body =
      if opts[:json],
        do: JSON.encode!(Enum.map(rows, &Map.put(&1, :title, titles[&1.id]))),
        else: Enum.map_join(rows, "\n", &row(&1, titles))

    {version, body}
  end

  defp holds?(_row, _titles, nil), do: true

  defp holds?(row, titles, text) do
    Enum.any?(
      [row.point, row.id, titles[row.id]],
      &(is_binary(&1) and String.contains?(&1, text))
    )
  end

  defp row(row, titles) do
    fields =
      [
        "contributors #{inspect(row.contributors)}",
        "merge #{row.merge}",
        row.override && "override #{inspect(row.override)}",
        "tier #{row.tier}",
        "contract test #{row.contract_test}",
        "since #{row.since}",
        row.deprecated && "deprecated #{inspect(row.deprecated)}"
      ]
      |> Enum.reject(&is_nil/1)
      |> Enum.join(", ")

    "#{row.package}  #{row.point}  #{row.id}  #{titles[row.id]}\n  #{fields}"
  end

  @requirement ~r/^###\s+Requirement:\s+`([a-z0-9-]+\/FR-\d+)`\s*-\s*(.+)$/m

  defp titles(root) do
    for rel <- Gatehouse.SourceRules.listed(
                 root,
                 ["openspec/specs/**/spec.md", "openspec/changes/*/specs/**/spec.md"],
                 excluded: true
               ),
        [_, id, title] <- Regex.scan(@requirement, File.read!(Path.join(root, rel))),
        into: %{},
        do: {id, String.trim(title)}
  end

  defp contract_version do
    module = Lagrange.Extension

    if Code.ensure_loaded?(module) and function_exported?(module, :contract_version, 0),
      do: apply(module, :contract_version, []),
      else: "unknown"
  end

  defp consumers(root, packages) do
    {_tiers, namespaces} = framework(packages)

    untagged =
      for package <- packages,
          path <- source_files(package),
          module <- References.untagged(path),
          into: MapSet.new(),
          do: module

    named(root, namespaces, &MapSet.member?(untagged, &1))
  end

  defp named(root, namespaces, keep?) do
    references =
      Gatehouse.SourceCache.memoized(fn memo ->
        root
        |> files()
        |> Enum.filter(&File.regular?(Path.join(root, &1)))
        |> Task.async_stream(
          fn file ->
            Gatehouse.SourceCache.memoized(memo, fn ->
              for module <- names(Path.join(root, file), namespaces),
                  keep?.(module),
                  do: {module, file}
            end)
          end,
          timeout: :infinity
        )
        |> Enum.flat_map(fn {:ok, found} -> found end)
      end)

    Gatehouse.SourceCache.save()
    Enum.sort(references)
  end

  @doc """
  `{:ok, report}` when the count of internal framework modules the product
  at `root` names is at most the one in `ceiling`, a path under `root`, else
  `{:error, report}`.
  """
  @spec verdict(Path.t(), Path.t(), [Path.t()]) :: {:ok | :error, String.t()}
  def verdict(root, ceiling, packages \\ Surface.packages()) do
    framework = framework(packages)
    references = references(root, framework)
    count = references |> Enum.uniq_by(&elem(&1, 0)) |> length()

    case File.read(Path.expand(ceiling, root)) do
      {:error, _} ->
        {:error,
         "gatehouse.tier (testing/FR-293): no ceiling at #{ceiling}; " <>
           "commit #{count} there, the internal framework modules this product names today"}

      {:ok, text} ->
        verdict(
          count,
          Gatehouse.DocRules.read_ceiling(text),
          ceiling,
          references,
          root,
          framework
        )
    end
  end

  defp verdict(count, ceiling, path, references, root, framework) do
    new = new(root, framework, references)
    head = "gatehouse.tier (testing/FR-293): #{count} internal framework modules named"

    cond do
      count > ceiling ->
        {:error,
         "#{head}, over the #{ceiling} that #{path} allows:\n" <>
           listing(if new == [], do: references, else: new) <>
           "\nname a public or extension module instead, or have the framework publish it"}

      count < ceiling ->
        {:ok, "#{head}, under the #{ceiling}: lower #{path} to #{count}" <> newly(new)}

      true ->
        {:ok, "#{head}, at the ceiling" <> newly(new)}
    end
  end

  defp newly([]), do: ""
  defp newly(new), do: "\nnewly named:\n" <> listing(new)

  defp listing(references),
    do: Enum.map_join(references, "\n", fn {module, file} -> "  #{inspect(module)}  #{file}" end)

  defp new(root, framework, references) do
    case git(root, ["rev-parse", "--verify", "--quiet", "HEAD"]) do
      {:ok, _} ->
        changed = MapSet.new(changed(root))
        kept = for {module, file} <- references, file not in changed, do: module
        before = MapSet.new(kept ++ at_head(root, changed, framework))
        Enum.reject(references, fn {module, _} -> MapSet.member?(before, module) end)

      {:error, _} ->
        references
    end
  end

  defp at_head(root, changed, framework) do
    scratch = Path.join([System.tmp_dir!(), "gatehouse-tier", "#{:erlang.phash2(root)}"])

    for file <- changed,
        Path.extname(file) in [".ex", ".exs"],
        {:ok, text} <- [git(root, ["show", "HEAD:./" <> file])],
        path = Path.join(scratch, file),
        :ok <- [File.mkdir_p(Path.dirname(path))],
        :ok <- [File.write(path, text)],
        module <- internal(path, framework),
        do: module
  end

  defp internal(path, {tiers, namespaces}) do
    for module <- names(path, namespaces),
        is_map_key(tiers, module) and tiers[module] not in @published,
        do: module
  end

  defp names(path, namespaces) do
    path
    |> References.walk(namespaces)
    |> References.full_names(namespaces)
    |> Enum.uniq()
  end

  defp source_files(package) do
    for rel <- Gatehouse.SourceRules.listed(package, "{lib,test_kit}/**/*.ex", excluded: true),
        do: Path.join(package, rel)
  end

  defp files(root) do
    case git(root, ~w(ls-files --cached --others --exclude-standard -- *.ex *.exs)) do
      {:ok, out} -> out |> String.split("\n", trim: true) |> Enum.uniq()
      {:error, message} -> raise "gatehouse.tier: #{message}"
    end
  end

  defp changed(root) do
    with {:ok, diff} <- git(root, ~w(diff --name-only --relative HEAD)),
         {:ok, new} <- git(root, ~w(ls-files --others --exclude-standard)) do
      String.split(diff <> "\n" <> new, "\n", trim: true)
    else
      {:error, message} -> raise "gatehouse.tier: #{message}"
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, _} -> {:error, "git #{hd(args)} failed: " <> String.trim(out)}
    end
  end
end
