defmodule LagrangeWeb.Experiments.BucketTest do
  @moduledoc "The bucket is a deterministic weighted function of visitor, key and version (`web-shell/FR-1952`, `web-shell/FR-1954`)."
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeWeb.Experiments.Bucket

  defmodule Preview do
    use LagrangeWeb.Experiments.Declaration, key: :preview, flag: true, rollout: 2000
  end

  defp visitor, do: Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)

  defp weights do
    gen all(cuts <- uniq_list_of(integer(1..9_999), min_length: 1, max_length: 4)) do
      bounds = Enum.sort(cuts) ++ [10_000]

      {weights, _floor} =
        Enum.map_reduce(bounds, 0, fn bound, floor -> {bound - floor, bound} end)

      Enum.with_index(weights, fn weight, index -> {:"v#{index}", weight} end)
    end
  end

  defp shares(variants, count \\ 100_000) do
    counts =
      Enum.frequencies(for _ <- 1..count, do: Bucket.variant(:front, 1, visitor(), variants))

    Map.new(variants, fn {name, _weight} -> {name, Map.get(counts, name, 0) / count} end)
  end

  @tag scenario: "web-shell/FR-1952/S1"
  property "the same visitor, key and version give the same declared variant" do
    check all(
            id <- string(:alphanumeric, min_length: 1),
            key <- member_of([:front, :preview, :pricing]),
            version <- positive_integer(),
            variants <- weights()
          ) do
      first = Bucket.variant(key, version, id, variants)
      assert first == Bucket.variant(key, version, id, variants)
      assert first in Keyword.keys(variants)
    end
  end

  @tag scenario: "web-shell/FR-1952/S2"
  test "shares over 100 000 visitors follow the weights within one percentage point" do
    for variants <- [[a: 5000, b: 5000], [a: 9000, b: 1000], [a: 3334, b: 3333, c: 3333]],
        {name, share} <- shares(variants) do
      assert_in_delta share, variants[name] / 10_000, 0.01, "#{inspect(variants)} #{name}"
    end
  end

  @tag scenario: "web-shell/FR-1954/S1"
  test "a 20% rollout turns on for between 19% and 21% of 100 000 visitors" do
    on = shares(Preview.experiment().variants)[:on]
    assert on >= 0.19 and on <= 0.21
  end
end
