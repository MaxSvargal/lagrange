if Code.ensure_loaded?(Gatehouse.Tests.Lanes) do
  defmodule LagrangeTestKit.Lanes do
    @moduledoc """
    The lane table a product gets from the tier registry (`testing/FR-1135`,
    `testing/FR-031`): one base lane per app with a test helper, holding back
    each tier with a gate lane, and that tier's own lanes beside them. A tier
    runs in its own lanes with `lane: {:gate, suites}` (`:tiers` for `mix
    test.tiers` alone, `:live` for `mix test.live`), or `lane: {:script, path}`. It pins no lane count, partition
    count or cases, so `Gatehouse.Budget` sizes them.

    Its functions also serve a project's own table: the gate and live lanes,
    a tier's `inputs:` and `preflight:`, and the tests a tier lane holds.
    """
    @moduledoc tier: :public

    @behaviour Gatehouse.Tests.Lanes.Table

    alias LagrangeTestKit.Tiers

    @impl true
    def base_lanes do
      held = held_tags()
      exclude = Enum.flat_map(held, &["--exclude", &1])
      plain = for dir <- app_dirs(Gatehouse.Config.root()), do: {app_name(dir), dir, exclude, []}
      plain ++ Enum.map(gate([]), &elem(&1, 1))
    end

    @impl true
    def split("tier-" <> _), do: :single
    def split(_name), do: :partitioned

    @impl true
    def prepare(lanes, _dir), do: preflight(lanes)

    @impl true
    def held_tags, do: tiers([]) |> Enum.map(&to_string(elem(&1, 0))) |> Enum.uniq()

    @impl true
    def gate_lanes(_args), do: Enum.map(gate([]), &elem(&1, 1))

    @impl true
    def named_lanes("live", _args), do: Enum.map(live([]), &elem(&1, 1))
    def named_lanes("tiers", _args), do: Enum.map(tiers([]), &elem(&1, 1))
    def named_lanes(_name, _args), do: []

    @impl true
    def mounted(dir), do: mounted_args(Path.join(Gatehouse.Config.root(), dir))

    @mounted ["--exclude", "test", "--include", "derived"]

    @doc """
    The args that run only the derived suites the kit mounts in the app at `path`, or `nil` when
    it mounts none: its test helper starts no kit, its config says `derived: false`, or it
    names no Ash domain.
    """
    @spec mounted_args(Path.t()) :: [String.t()] | nil
    def mounted_args(path) do
      read = fn file ->
        case File.read(Path.join(path, file)) do
          {:ok, text} -> text
          {:error, _reason} -> ""
        end
      end

      config = Enum.map_join(["mix.exs", "config/config.exs", "config/test.exs"], "\n", read)

      if read.("test/test_helper.exs") =~ "LagrangeTestKit.start" and
           config =~ ~r/\bash_domains:|\bdomains:/ and
           not (config =~ ~r/^[^#\n]*\bderived:\s*false/m),
         do: @mounted
    end

    defp app_dirs(root) do
      own = if File.regular?(Path.join(root, "test/test_helper.exs")), do: [""], else: []

      apps =
        case Mix.Project.config()[:apps_path] do
          nil ->
            []

          apps_path ->
            for helper <-
                  Path.wildcard(Path.join([root, apps_path, "*", "test", "test_helper.exs"])),
                do: helper |> Path.dirname() |> Path.dirname() |> Path.relative_to(root)
        end

      own ++ Enum.sort(apps)
    end

    defp app_name(""), do: "test"
    defp app_name(dir), do: Path.basename(dir)

    @type lane ::
            {String.t(), String.t(), [String.t()] | {:script, String.t()},
             [{String.t(), String.t()}]}

    @doc """
    The prepush tier lanes, each with its tag. `env` is a base list or a
    function of the suite's directory. Raises naming the tier when a gate lane
    directory has no `inputs:` (`testing/FR-1041`).
    """
    @spec gate(list() | (String.t() -> list()), [Tiers.tier() | keyword()]) :: [{atom(), lane()}]
    def gate(env, tiers \\ Tiers.all()) do
      for tier <- tiers, {_name, dir, args, _env} = lane <- lanes(tier, :gate, env) do
        if is_list(args), do: inputs(tier, dir)
        {tier[:tag], lane}
      end
    end

    @doc "The `mix test.tiers` lanes: the gate lanes and those of `lane: {:tiers, suites}`."
    @spec tiers(list() | (String.t() -> list()), [Tiers.tier() | keyword()]) :: [{atom(), lane()}]
    def tiers(env, tiers \\ Tiers.all()) do
      only =
        for tier <- tiers, {_name, dir, _args, _env} = lane <- lanes(tier, :tiers, env) do
          inputs(tier, dir)
          {tier[:tag], lane}
        end

      gate(env, tiers) ++ only
    end

    @doc """
    The globs of the files outside the Elixir closure that the tests of `tier`
    (its entry or its tag) in `dir` read, or `:all`: its `inputs:`, `:all` or a
    map from each gate lane directory to either, or to `{:scenario, fallback}`
    for a directory whose Molecule files key over their own scenario's inputs
    and any other file over `fallback` (`testing/FR-1072`).
    """
    @spec inputs(keyword() | atom(), String.t()) ::
            [String.t()] | :all | {:scenario, [String.t()] | :all}
    def inputs(tag, dir) when is_atom(tag),
      do: inputs(Enum.find(Tiers.all(), &(&1[:tag] == tag)), dir)

    def inputs(tier, dir) do
      case tier[:inputs] do
        :all ->
          :all

        %{^dir => globs} when globs == :all or is_list(globs) ->
          globs

        %{^dir => {:scenario, fallback} = scenario} when fallback == :all or is_list(fallback) ->
          scenario

        _ ->
          raise ArgumentError,
                "tier #{tier[:tag]} declares no inputs: for #{dir} (testing/FR-1041)"
      end
    end

    @doc """
    Runs the `preflight:` of each tier with a lane in `lanes` before any of
    them starts (`testing/FR-1074`). A tier's `preflight:` maps a lane
    directory to steps, each `{dir, argv}` or `{dir, {:tests, globs}}`, run in
    `dir` with `env` (a list or a function of `dir`). A failed step raises
    naming the tier and the command, so no lane starts; a glob that matches no
    file raises too. Returns `lanes`.
    """
    def preflight(lanes, opts \\ []) do
      tiers = Keyword.get_lazy(opts, :tiers, &Tiers.all/0)
      root = Keyword.get(opts, :root, Gatehouse.Config.root())
      env = Keyword.get(opts, :env, [])

      steps =
        for tier <- tiers,
            is_map(tier[:preflight]),
            {_name, dir, _args, _env} = lane <- lanes,
            of_tier?(lane, tier[:tag]),
            step <- Map.get(tier[:preflight], dir, []),
            uniq: true,
            do: {tier[:tag], step}

      for {tag, {dir, command}} <- steps do
        argv = argv(command, Path.join(root, dir), tag)
        Mix.shell().info("  preflight #{tag}: #{Enum.join(argv, " ")} in #{dir}")
        opts = [cd: Path.join(root, dir), env: base(env, dir), stderr_to_stdout: true]

        case System.cmd(hd(argv), tl(argv), opts) do
          {_out, 0} ->
            :ok

          {out, status} ->
            Mix.raise(
              "the preflight of tier #{tag} failed, so none of its lanes started: " <>
                "`#{Enum.join(argv, " ")}` in #{dir} exited #{status}\n" <> tail(out)
            )
        end
      end

      lanes
    end

    defp of_tier?({_name, _dir, ["--only", tag | _], _env}, tier), do: tag == Atom.to_string(tier)
    defp of_tier?({name, _dir, {:script, _}, _env}, tier), do: name == "tier-#{tier}"
    defp of_tier?(_lane, _tier), do: false

    defp argv({:tests, globs}, cwd, tag) do
      files =
        for glob <- globs do
          case cwd |> Path.join(glob) |> Path.wildcard() do
            [] -> Mix.raise("the preflight of tier #{tag} names #{glob}, which matches no file")
            paths -> Enum.map(paths, &Path.relative_to(&1, cwd))
          end
        end

      ["mix", "test", "--warnings-as-errors" | Enum.uniq(List.flatten(files))]
    end

    defp argv(argv, _cwd, _tag) when is_list(argv), do: argv

    defp tail(out), do: out |> String.split("\n") |> Enum.take(-40) |> Enum.join("\n")

    @doc "Those of `tags` whose tier has a probe that answers no here."
    @spec off([atom()]) :: [atom()]
    def off(tags) do
      for tier <- Tiers.all(),
          tier[:tag] in tags,
          probe = tier[:probe],
          probe.(System.get_env()) != true,
          do: tier[:tag]
    end

    @impl true
    @doc """
    Each of `tests` (relative to `root`) whose `@moduletag` names a tier with a
    gate lane here, with that tag: the tier lane runs it, and no plain or
    machine-global lane does (`testing/FR-074`).
    """
    @spec held(Path.t(), [String.t()]) :: %{String.t() => atom()}
    def held(root, tests) do
      tags = tiers([]) |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

      for test <- tests,
          source = File.read!(Path.join(root, test)),
          named = names(source, [:moduletag]),
          tag = Enum.find(tags, &(Atom.to_string(&1) in named)),
          tag,
          into: %{},
          do: {test, tag}
    end

    @doc "Whether `source` tags a module, describe or test with `tag`."
    @spec tagged?(String.t(), atom() | String.t()) :: boolean()
    def tagged?(source, tag),
      do: to_string(tag) in names(source, [:moduletag, :describetag, :tag])

    defp names(source, attributes) do
      case Code.string_to_quoted(source) do
        {:ok, ast} ->
          ast
          |> Macro.prewalk([], fn
            {:@, _, [{attribute, _, [value]}]} = node, acc ->
              {node, if(attribute in attributes, do: tag_names(value) ++ acc, else: acc)}

            node, acc ->
              {node, acc}
          end)
          |> elem(1)

        {:error, _} ->
          []
      end
    end

    defp tag_names(tag) when is_atom(tag), do: [Atom.to_string(tag)]
    defp tag_names(tags) when is_list(tags), do: Enum.flat_map(tags, &tag_name/1)
    defp tag_names(_value), do: []

    defp tag_name({key, _value}) when is_atom(key), do: [Atom.to_string(key)]
    defp tag_name(key) when is_atom(key), do: [Atom.to_string(key)]
    defp tag_name(_value), do: []

    @doc "The `mix test.live` lanes, each with its tag."
    @spec live(list() | (String.t() -> list())) :: [{atom(), lane()}]
    def live(env) do
      for tier <- Tiers.all(),
          lane <- lanes(tier, :live, env),
          do: {tier[:tag], lane}
    end

    defp lanes(tier, kind, env) do
      tag = tier[:tag]

      case {kind, tier[:lane]} do
        {:gate, {:script, script}} ->
          [{"tier-#{tag}", ".", {:script, script}, []}]

        {kind, {kind, suites}} ->
          if tier[:lane_os] in [nil, :os.type()] do
            for suite <- suites do
              switch = if on = tier[:switch], do: [{on, "1"}], else: []

              {name(kind, tag, suite), suite, ["--only", Atom.to_string(tag)],
               switch ++ (tier[:lane_env] || []) ++ base(env, suite)}
            end
          else
            []
          end

        _other ->
          []
      end
    end

    defp name(kind, tag, suite) do
      prefix = if kind == :live, do: "live", else: "tier"

      case Path.basename(suite) do
        base when base in [".", ""] -> "#{prefix}-#{tag}"
        base -> "#{prefix}-#{tag}-#{String.replace_prefix(base, "lagrange_", "")}"
      end
    end

    defp base(env, suite) when is_function(env, 1), do: env.(suite)
    defp base(env, _suite), do: env
  end
end
