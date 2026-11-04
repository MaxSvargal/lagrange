defmodule Gatehouse.Tier do
  @moduledoc """
  A product's references to framework modules that are neither public nor
  extension tier, held under a committed ceiling (`testing/FR-293`).

  The framework is every resolved dependency holding an `api.snapshot`,
  read where the product's build finds it; the product is every `.ex` and
  `.exs` file under the root that git tracks or does not ignore. A module is
  new when the files at `HEAD` do not name it.
  """

  alias Gatehouse.Graph.{References, Surface}

  @published [:public, :extension]

  @type framework :: {%{module() => atom()}, [module()]}

  @doc "The tier of each module the `lib` of `packages` defines, and their root namespaces."
  @spec framework([Path.t()]) :: framework()
  def framework(packages \\ Surface.packages()) do
    tiers =
      for package <- packages,
          path <- Path.wildcard(Path.join(package, "{lib,test_kit}/**/*.ex")),
          {module, tier} <- References.tiers(path),
          into: %{},
          do: {module, tier}

    {tiers, tiers |> Map.keys() |> Surface.namespaces()}
  end

  @doc "Each `{module, file}` where a product file under `root` names an internal framework module."
  @spec references(Path.t(), framework()) :: [{module(), String.t()}]
  def references(root, framework) do
    references =
      Gatehouse.SourceCache.memoized(fn memo ->
        root
        |> files()
        |> Enum.filter(&File.regular?(Path.join(root, &1)))
        |> Task.async_stream(
          fn file ->
            Gatehouse.SourceCache.memoized(memo, fn ->
              for module <- internal(Path.join(root, file), framework), do: {module, file}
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
    for module <- path |> References.walk(namespaces) |> References.full_names(namespaces),
        is_map_key(tiers, module) and tiers[module] not in @published,
        uniq: true,
        do: module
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
