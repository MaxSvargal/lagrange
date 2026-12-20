defmodule Lagrange.Loop.Skills do
  @moduledoc """
  Finds the skill a role invokes in a worktree (`coding-loop/FR-002`): a
  copy under `.claude/skills/<name>/SKILL.md` is invoked by its bare name,
  and a skill an enabled plugin provides by its plugin-qualified name
  `plugin:name`. A plugin is enabled in `.claude/settings.json` or
  `.claude/settings.local.json` and found through the project's
  `extraKnownMarketplaces` directory source, the installed plugin list or a
  known marketplace under the agent CLI's configuration directory: the
  `config_dir:` option, which the loop passes from `loop: [config_dir:]`,
  default `~/.claude` of the loop's user, never the process's
  `CLAUDE_CONFIG_DIR` (`coding-loop/FR-471`).

  A skill's record (`coding-loop/FR-144`) names it, how it is invoked,
  its source (the worktree path `.claude/skills/<name>`, or
  `plugin@version`) and the SHA-256 of its directory's files read in name
  order, so a run shows which instructions it ran.

  A platform skill no copy or plugin provides resolves to the pinned
  platform's shipped copy, which a slot links by its bare name
  (`coding-loop/FR-10459`); `drifted/1` names a kept copy that differs
  from it.
  """

  @type skill :: %{name: String.t(), invoked: String.t(), source: String.t(), dir: Path.t()}

  @doc "How the worktree invokes the skill `name`, or `:error` when no source provides it."
  @spec find(Path.t(), String.t(), keyword()) :: {:ok, String.t()} | :error
  def find(worktree, name, opts \\ []) do
    with {:ok, skill} <- resolve(worktree, name, opts), do: {:ok, skill.invoked}
  end

  @doc "The skill `name` as the worktree finds it, or `:error`."
  @spec resolve(Path.t(), String.t(), keyword()) :: {:ok, skill()} | :error
  def resolve(worktree, name, opts \\ []) do
    local = Path.join([".claude", "skills", name])

    if File.regular?(Path.join([worktree, local, "SKILL.md"])) do
      {:ok, %{name: name, invoked: name, source: local, dir: Path.join(worktree, local)}}
    else
      config = Keyword.get_lazy(opts, :config_dir, &config_dir/0)
      settings = settings(worktree)

      settings
      |> enabled()
      |> Enum.find_value(fn key ->
        with {:ok, dir} <- plugin_dir(worktree, settings, config, key),
             {:ok, plugin, version, skill_dir} <- provides(dir, key, name) do
          {:ok,
           %{
             name: name,
             invoked: "#{plugin}:#{name}",
             source: "#{plugin}@#{version}",
             dir: skill_dir
           }}
        else
          _ -> nil
        end
      end) || pinned(worktree, name)
    end
  end

  defp pinned(worktree, name) do
    with root when is_binary(root) <- platform(worktree),
         dir = Path.join(root, name),
         true <- File.regular?(Path.join(dir, "SKILL.md")) do
      {:ok, %{name: name, invoked: name, source: Path.relative_to(dir, worktree), dir: dir}}
    else
      _ -> :error
    end
  end

  @platform [
    "packages/gatehouse_openspec",
    "deps/gatehouse_openspec",
    "deps/lagrange/packages/gatehouse_openspec"
  ]

  @doc "The pinned platform's shipped skills directory under `root`, or nil."
  @spec platform(Path.t()) :: Path.t() | nil
  def platform(root) do
    Enum.find_value(@platform, fn package ->
      dir = Path.join([root, package, "priv/claude_plugin/skills"])
      File.dir?(dir) && dir
    end)
  end

  @doc "The platform skills `root` keeps as a directory under `.claude/skills/` whose files differ from the pinned copy."
  @spec drifted(Path.t()) :: [String.t()]
  def drifted(root) do
    for source <- List.wrap(platform(root)),
        dir <- Path.wildcard(Path.join(source, "*")),
        local = Path.join([root, ".claude/skills", Path.basename(dir)]),
        match?({:ok, %{type: :directory}}, File.lstat(local)),
        hash(local) != hash(dir),
        do: Path.basename(dir)
  end

  @doc "The records of the skills `names` the worktree finds, in order; an absent one is left out."
  @spec records(Path.t(), [String.t()], keyword()) :: [map()]
  def records(worktree, names, opts \\ []) do
    for name <- names, {:ok, skill} <- [resolve(worktree, name, opts)] do
      %{
        "name" => skill.name,
        "invoked" => skill.invoked,
        "source" => skill.source,
        "hash" => hash(skill.dir)
      }
    end
  end

  @doc """
  The SHA-256, lowercase hex, of every file under `dir` read in the order
  of their relative paths, each path and its bytes framed by their sizes.
  """
  @spec hash(Path.t()) :: String.t()
  def hash(dir) do
    dir
    |> Path.join("**")
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.map(&{Path.relative_to(&1, dir), &1})
    |> Enum.sort()
    |> Enum.reduce(:crypto.hash_init(:sha256), fn {rel, file}, acc ->
      body = File.read!(file)
      :crypto.hash_update(acc, [<<byte_size(rel)::64>>, rel, <<byte_size(body)::64>>, body])
    end)
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp config_dir, do: Lagrange.Loop.Config.config_dir([])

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
    version = Map.get(manifest, "version") || "unversioned"

    roots =
      case Map.get(manifest, "skills") do
        list when is_list(list) -> ["skills" | list]
        path when is_binary(path) -> ["skills", path]
        _ -> ["skills"]
      end

    case Enum.find(roots, &File.regular?(Path.join([dir, &1, name, "SKILL.md"]))) do
      nil -> :error
      root -> {:ok, plugin, version, Path.expand(Path.join(root, name), dir)}
    end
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
