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

  @doc "The prepush tier lanes, each with its tag. `env` is a base list or a function of the suite's directory."
  @spec gate(list() | (String.t() -> list())) :: [{atom(), lane()}]
  def gate(env) do
    for tier <- tiers(),
        lane <- lanes(tier, :gate, env),
        do: {tier[:tag], lane}
  end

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
