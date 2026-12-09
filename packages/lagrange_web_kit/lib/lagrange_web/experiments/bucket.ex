defmodule LagrangeWeb.Experiments.Bucket do
  @moduledoc """
  A visitor's weighted variant (`web-shell/FR-1952`): `:erlang.phash2/2` of
  `{key, version, visitor_id}` into 10 000 buckets, then the variant whose
  cumulative weight range holds the bucket, in declaration order.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Experiments"

  @doc "The variant of `visitor_id` under `key` at `version` with `variants` weighted to 10 000."
  @spec variant(atom(), pos_integer(), String.t(), [{atom(), non_neg_integer()}]) :: atom()
  def variant(key, version, visitor_id, variants) do
    bucket = :erlang.phash2({key, version, visitor_id}, 10_000)

    Enum.reduce_while(variants, 0, fn {name, weight}, floor ->
      if bucket < floor + weight, do: {:halt, name}, else: {:cont, floor + weight}
    end)
  end
end
