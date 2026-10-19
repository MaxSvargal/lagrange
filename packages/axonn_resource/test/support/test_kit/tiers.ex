defmodule Axonn.TestKit.Tiers do
  @moduledoc """
  The tier registry (`testing/FR-031`): the generic tiers in `tiers.exs`
  beside this file, and a product's `ops/tiers.exs`, whose entries add
  tiers or extend a generic one of the same tag with where it runs. A tier
  is on when its `switch:` variable is `1` or `true`, or its `probe:`
  answers true.
  """

  @generic Path.expand("tiers.exs", __DIR__)
  @product Path.expand("../../../../../ops/tiers.exs", __DIR__)
  @fields [:tag, :needs, :turned_on, :runs_in, :switch, :probe]

  @type tier :: %{required(:tag) => atom(), optional(atom()) => term()}

  @doc "Every declared tier: the generic ones, then the product's."
  @spec all() :: [tier()]
  def all do
    (read(@generic) ++ read(@product))
    |> Enum.reduce([], fn entry, acc ->
      case Enum.find_index(acc, &(&1[:tag] == entry[:tag])) do
        nil -> acc ++ [entry]
        at -> List.update_at(acc, at, &Keyword.merge(&1, entry))
      end
    end)
    |> Enum.map(&Map.merge(Map.new(@fields, fn field -> {field, nil} end), Map.new(&1)))
  end

  @doc "The declared tags."
  @spec tags() :: [atom()]
  def tags, do: Enum.map(all(), & &1.tag)

  @doc "The entries in the data file at `path`, or none when it is absent."
  @spec read(Path.t()) :: [keyword()]
  def read(path) do
    if File.regular?(path), do: path |> Code.eval_file() |> elem(0), else: []
  end

  @doc "Whether `tier` is on under `env`, a probe in `probes` replacing its own."
  @spec on?(tier(), map(), map()) :: boolean()
  def on?(tier, env, probes \\ %{}) do
    cond do
      probe = probes[tier.tag] -> probe.(env) == true
      tier.switch -> env[tier.switch] in ["1", "true"]
      tier.probe -> tier.probe.(env) == true
      true -> false
    end
  end
end
