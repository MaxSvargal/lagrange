defmodule Lagrange.Loop.Skills do
  @moduledoc """
  Finds the skill a role invokes in a worktree (`coding-loop/FR-002`): a
  copy under `.claude/skills/<name>/SKILL.md` is invoked by its bare name,
  and a skill an enabled plugin provides by its plugin-qualified name
  `plugin:name`. A plugin is enabled in `.claude/settings.json` or
  `.claude/settings.local.json` and found through the project's
  `extraKnownMarketplaces` directory source, the installed plugin list or a
  known marketplace under `CLAUDE_CONFIG_DIR` (default `~/.claude`).
  """

  @spec find(Path.t(), String.t(), keyword()) :: {:ok, String.t()} | :error
  def find(worktree, name, opts \\ []) do
    if File.regular?(Path.join([worktree, ".claude", "skills", name, "SKILL.md"])) do
      {:ok, name}
    else
      config = Keyword.get_lazy(opts, :config_dir, &config_dir/0)
      settings = settings(worktree)

      settings
      |> enabled()
      |> Enum.find_value(:error, fn key ->
        with {:ok, dir} <- plugin_dir(worktree, settings, config, key),
             {:ok, plugin} <- provides(dir, key, name) do
          {:ok, "#{plugin}:#{name}"}
        else
          _ -> nil
        end
      end)
    end
  end

  defp config_dir do
    System.get_env("CLAUDE_CONFIG_DIR") || Path.join(System.user_home!(), ".claude")
  end

  defp settings(worktree) do
    ["settings.json", "settings.local.json"]
    |> Enum.map(&json(Path.join([worktree, ".claude", &1])))
    |> Enum.reduce(%{}, fn s, acc ->
      Map.merge(acc, s, fn _k, a, b ->
        if is_map(a) and is_map(b), do: Map.merge(a, b), else: b
      end)
    end)
  end

  defp enabled(settings) do
    for {key, true} <- Map.get(settings, "enabledPlugins", %{}) || %{}, is_binary(key), do: key
  end

  defp plugin_dir(worktree, settings, config, key) do
    {plugin, market} = split(key)

    declared(worktree, settings, market, plugin) ||
      installed(config, key) ||
      known(config, market, plugin) ||
      :error
  end

  defp split(key) do
    case String.split(key, "@", parts: 2) do
      [plugin, market] -> {plugin, market}
      [plugin] -> {plugin, nil}
    end
  end

  defp declared(worktree, settings, market, plugin) do
    case get_in(settings, ["extraKnownMarketplaces", market, "source"]) do
      %{"source" => "directory", "path" => path} when is_binary(path) ->
        in_market(Path.expand(path, worktree), plugin)

      _ ->
        nil
    end
  end

  defp installed(config, key) do
    case get_in(json(Path.join([config, "plugins", "installed_plugins.json"])), ["plugins", key]) do
      [%{"installPath" => path} | _] when is_binary(path) -> dir(path)
      %{"installPath" => path} when is_binary(path) -> dir(path)
      _ -> nil
    end
  end

  defp known(config, market, plugin) do
    case get_in(json(Path.join([config, "plugins", "known_marketplaces.json"])), [market]) do
      %{"installLocation" => path} when is_binary(path) -> in_market(path, plugin)
      _ -> nil
    end
  end

  defp in_market(root, plugin) do
    root
    |> Path.join(".claude-plugin/marketplace.json")
    |> json()
    |> Map.get("plugins", [])
    |> Enum.find_value(fn
      %{"name" => ^plugin, "source" => source} when is_binary(source) ->
        dir(Path.expand(source, root))

      _ ->
        nil
    end)
  end

  defp dir(path), do: if(File.dir?(path), do: {:ok, path})

  defp provides(dir, key, name) do
    manifest = json(Path.join(dir, ".claude-plugin/plugin.json"))
    plugin = Map.get(manifest, "name") || elem(split(key), 0)

    roots =
      case Map.get(manifest, "skills") do
        list when is_list(list) -> ["skills" | list]
        path when is_binary(path) -> ["skills", path]
        _ -> ["skills"]
      end

    if Enum.any?(roots, &File.regular?(Path.join([dir, &1, name, "SKILL.md"]))),
      do: {:ok, plugin},
      else: :error
  end

  defp json(path) do
    with {:ok, body} <- File.read(path),
         {:ok, %{} = map} <- JSON.decode(body) do
      map
    else
      _ -> %{}
    end
  end
end
