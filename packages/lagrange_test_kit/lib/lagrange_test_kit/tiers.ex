defmodule LagrangeTestKit.Tiers do
  @moduledoc """
  The tier registry (`testing/FR-031`): the generic tiers in `tiers.exs`
  beside this file, and a product's `ops/tiers.exs`, whose entries add
  tiers or extend a generic one of the same tag with where it runs. A tier
  is on when its `switch:` variable is `1` or `true`, or its `probe:`
  answers true.
  """
  @moduledoc tier: :internal

  @generic {LagrangeTestKit.Tiers.Generic, Path.expand("tiers.exs", __DIR__)}
  @fields [:tag, :needs, :turned_on, :runs_in, :switch, :probe]

  @type tier :: %{required(:tag) => atom(), optional(atom()) => term()}

  @doc false
  @spec all() :: [tier()]
  def all do
    [@generic, {Ops.Tiers, project_file("ops/tiers.exs")}]
    |> Enum.flat_map(&read/1)
    |> Enum.reduce([], fn entry, acc ->
      case Enum.find_index(acc, &(&1[:tag] == entry[:tag])) do
        nil -> acc ++ [entry]
        at -> List.update_at(acc, at, &Keyword.merge(&1, entry))
      end
    end)
    |> Enum.map(&Map.merge(Map.new(@fields, fn field -> {field, nil} end), Map.new(&1)))
  end

  @doc false
  @spec tags() :: [atom()]
  def tags, do: Enum.map(all(), & &1.tag)

  @doc "The first `rel` under the working directory or the two above it, or `nil`."
  @spec project_file(Path.t()) :: Path.t() | nil
  def project_file(rel) do
    ["", "..", "../.."]
    |> Enum.map(&Path.expand(Path.join(&1, rel)))
    |> Enum.find(&File.regular?/1)
  end

  defp read({module, path}) do
    if not Code.ensure_loaded?(module) and is_binary(path), do: Code.require_file(path)
    if Code.ensure_loaded?(module), do: apply(module, :entries, []), else: []
  end

  @doc false
  @spec on?(tier(), map(), map()) :: boolean()
  def on?(tier, env, probes \\ %{}) do
    cond do
      probe = probes[tier.tag] -> probe.(env) == true
      tier.switch -> Enum.any?(switches(tier.switch), &(env[&1] in ["1", "true"]))
      tier.probe -> tier.probe.(env) == true
      true -> false
    end
  end

  @doc "A tier switch's names: a `LAGRANGE_` one also reads its `AXONN_` name for one pin (`testing/FR-292`)."
  @spec switches(String.t()) :: [String.t()]
  def switches("LAGRANGE_" <> name = switch), do: [switch, "AXONN_" <> name]
  def switches(switch), do: [switch]
end
