defmodule Ops.TierLanes do
  @moduledoc """
  `mix test.tiers`' and `mix test.live`' lanes, derived from the tier
  registry (`testing/FR-031`).
  """

  @root Path.expand("../..", __DIR__)
  @sources [
    {LagrangeTestKit.Tiers.Generic, "packages/lagrange_test_kit/lib/lagrange_test_kit/tiers.exs"},
    {Ops.Tiers, "ops/tiers.exs"}
  ]

  @type lane ::
          {String.t(), String.t(), [String.t()] | {:script, String.t()},
           [{String.t(), String.t()}]}

  @doc "Each declared tier's data, generic then product, a product entry extending the generic one of its tag."
  @spec tiers() :: [keyword()]
  def tiers do
    for {module, file} <- @sources,
        entry <- entries(module, Path.join(@root, file)),
        reduce: [] do
      acc ->
        case Enum.find_index(acc, &(&1[:tag] == entry[:tag])) do
          nil -> acc ++ [entry]
          at -> List.update_at(acc, at, &Keyword.merge(&1, entry))
        end
    end
  end

  defp entries(module, path) do
    if not Code.ensure_loaded?(module) and File.regular?(path), do: Code.require_file(path)
    if Code.ensure_loaded?(module), do: apply(module, :entries, []), else: []
  end

  @doc """
  The prepush tier lanes, each with its tag. `env` is a base list or a
  function of the suite's directory. Raises naming the tier when a gate lane
  directory has no `inputs:` (`testing/FR-1041`).
  """
  @spec gate(list() | (String.t() -> list()), [keyword()]) :: [{atom(), lane()}]
  def gate(env, tiers \\ tiers()) do
    for tier <- tiers, {_name, dir, args, _env} = lane <- lanes(tier, :gate, env) do
      if is_list(args), do: inputs(tier, dir)
      {tier[:tag], lane}
    end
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
  def inputs(tag, dir) when is_atom(tag), do: inputs(Enum.find(tiers(), &(&1[:tag] == tag)), dir)

  def inputs(tier, dir) do
    case tier[:inputs] do
      :all ->
        :all

      %{^dir => globs} when globs == :all or is_list(globs) ->
        globs

      %{^dir => {:scenario, fallback} = scenario} when fallback == :all or is_list(fallback) ->
        scenario

      _ ->
        raise ArgumentError, "tier #{tier[:tag]} declares no inputs: for #{dir} (testing/FR-1041)"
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
    tiers = Keyword.get_lazy(opts, :tiers, &tiers/0)
    root = Keyword.get(opts, :root, @root)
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
    for tier <- tiers(),
        tier[:tag] in tags,
        probe = tier[:probe],
        probe.(System.get_env()) != true,
        do: tier[:tag]
  end

  @doc """
  Each of `tests` (relative to `root`) whose `@moduletag` names a tier with a
  gate lane here, with that tag: the tier lane runs it, and no plain or
  machine-global lane does (`testing/FR-074`).
  """
  @spec held(Path.t(), [String.t()]) :: %{String.t() => atom()}
  def held(root, tests) do
    tags = gate([]) |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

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
  def tagged?(source, tag), do: to_string(tag) in names(source, [:moduletag, :describetag, :tag])

  @doc """
  The Molecule scenarios `source` runs by a literal name in `LagrangeHost.Molecule.run/4`, sorted,
  or `nil` when a call names its scenario by anything but a literal, passes fewer or more arguments
  than a direct call, or the source does not parse (`testing/FR-1072`). A source with no such call
  names `[]`.
  """
  @spec scenarios(String.t()) :: [String.t()] | nil
  def scenarios(source) do
    with {:ok, ast} <- Code.string_to_quoted(source) do
      {_ast, calls} =
        Macro.prewalk(ast, [], fn
          {{:., _, [{:__aliases__, _, aliases}, :run]}, _, args} = node, acc ->
            if List.last(aliases) == :Molecule, do: {node, [args | acc]}, else: {node, acc}

          node, acc ->
            {node, acc}
        end)

      names = for [_config, _root, name | _opts] <- calls, is_binary(name), do: name

      if length(names) == length(calls) and Enum.all?(calls, &(length(&1) in [3, 4])),
        do: names |> Enum.uniq() |> Enum.sort(),
        else: nil
    else
      _unparsed -> nil
    end
  end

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
    for tier <- tiers(),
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
             switch ++ Keyword.get(tier, :lane_env, []) ++ base(env, suite)}
          end
        else
          []
        end

      _other ->
        []
    end
  end

  defp name(kind, tag, suite) do
    prefix = if kind == :gate, do: "tier", else: "live"

    "#{prefix}-#{tag}-#{String.replace_prefix(Path.basename(suite), "lagrange_", "")}"
  end

  defp base(env, suite) when is_function(env, 1), do: env.(suite)
  defp base(env, _suite), do: env
end
