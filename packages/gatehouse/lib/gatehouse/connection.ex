defmodule Gatehouse.Connection do
  @moduledoc """
  The framework keys a product's config files set, held under a committed
  ceiling (`platform/FR-089`).

  The framework is every resolved dependency holding an `api.snapshot`, the
  app named after its directory and the modules its `lib` defines. A framework
  key is a root key of a `config` call on such an app, or a key that names such
  a module under any other app. Each root key counts once wherever it is set,
  so `config :app, a: 1, b: 2` is two and `config :app, Module, a: 1, b: 2` is
  one. A `config` call whose app is not a literal is not counted.
  The config files are `config/**/*.exs` and `apps/*/config/**/*.exs`, read
  without evaluating them. A key is new when the file at `HEAD` does not set it.
  """

  alias Gatehouse.Graph.Surface
  alias Gatehouse.PackageSurface

  @config_files ["config/**/*.exs", "apps/*/config/**/*.exs"]

  @type framework :: {apps :: MapSet.t(String.t()), modules :: MapSet.t(module())}
  @type key :: {app :: atom(), key :: String.t(), file :: String.t()}

  @doc "The app names and modules `packages` hold."
  @spec framework([Path.t()]) :: framework()
  def framework(packages \\ Surface.packages()),
    do: {MapSet.new(packages, &Path.basename/1), Surface.defined(packages)}

  @doc "Each framework key the config files under `root` set, sorted."
  @spec keys(Path.t(), framework()) :: [key()]
  def keys(root, framework) do
    @config_files
    |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
    |> Enum.flat_map(fn path ->
      in_source(File.read!(path), Path.relative_to(path, root), framework)
    end)
    |> Enum.sort()
  end

  @doc """
  `{:ok, report}` when the count of framework keys the config files under
  `root` set is at most the one in `ceiling`, a path under `root`, else
  `{:error, report}`.
  """
  @spec verdict(Path.t(), Path.t(), [Path.t()]) :: {:ok | :error, String.t()}
  def verdict(root, ceiling, packages \\ Surface.packages()) do
    framework = framework(packages)
    keys = keys(root, framework)
    count = length(keys)

    case File.read(Path.expand(ceiling, root)) do
      {:error, _} ->
        {:error,
         "gatehouse.connection (platform/FR-089): no ceiling at #{ceiling}; " <>
           "commit #{count} there, the framework keys this product sets today"}

      {:ok, text} ->
        new = keys -- at_head(root, keys, framework)
        report(count, Gatehouse.DocRules.read_ceiling(text), ceiling, keys, new)
    end
  end

  defp report(count, ceiling, path, keys, new) do
    head = "gatehouse.connection (platform/FR-089): #{count} framework keys set"

    cond do
      count > ceiling ->
        {:error,
         "#{head}, over the #{ceiling} that #{path} allows:\n" <>
           listing(if new == [], do: keys, else: new) <>
           "\nlet the package's default or the product definition hold the value instead"}

      count < ceiling ->
        {:ok, "#{head}, under the #{ceiling}: lower #{path} to #{count}" <> newly(new)}

      true ->
        {:ok, "#{head}, at the ceiling" <> newly(new)}
    end
  end

  defp newly([]), do: ""
  defp newly(new), do: "\nnewly set:\n" <> listing(new)

  defp listing(keys),
    do: Enum.map_join(keys, "\n", fn {app, key, file} -> "  #{inspect(app)}, #{key}  #{file}" end)

  defp at_head(root, keys, framework) do
    for file <- keys |> Enum.map(&elem(&1, 2)) |> Enum.uniq(),
        {text, 0} <- [
          System.cmd("git", ["show", "HEAD:./" <> file], cd: root, stderr_to_stdout: true)
        ],
        key <- in_source(text, file, framework),
        do: key
  end

  defp in_source(text, file, framework) do
    ast = Code.string_to_quoted!(text, file: file)
    aliases = PackageSurface.aliases(ast)

    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {:config, _meta, [app, first | rest]} = node, found when is_atom(app) ->
          named = for key <- root_keys(first, rest, aliases), do: {app, key}
          {node, Enum.filter(named, &framework?(&1, framework)) ++ found}

        node, found ->
          {node, found}
      end)

    for {app, key} <- found, do: {app, label(key), file}
  end

  defp root_keys(keyword, [], _aliases) when is_list(keyword), do: Keyword.keys(keyword)
  defp root_keys({:__aliases__, _meta, parts}, _rest, aliases), do: [module(parts, aliases)]
  defp root_keys(atom, _rest, _aliases) when is_atom(atom), do: [atom]
  defp root_keys(other, _rest, _aliases), do: [Macro.to_string(other)]

  defp module(parts, aliases) do
    resolved = PackageSurface.resolve(parts, aliases)
    if Enum.all?(resolved, &is_atom/1), do: Module.concat(resolved), else: Macro.to_string(parts)
  end

  defp framework?({app, key}, {apps, modules}),
    do: MapSet.member?(apps, Atom.to_string(app)) or MapSet.member?(modules, key)

  defp label(key) when is_atom(key), do: inspect(key)
  defp label(key), do: key
end
