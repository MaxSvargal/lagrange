defmodule LagrangeAdminWeb.WebExperimentStatsTest do
  @moduledoc """
  The page's statistics against published values (`admin-console/FR-064`).

  The first rows are the spec's table. The last three are closed forms, not
  a statistics package: the Wilson upper bound at zero successes is
  z²/(n + z²); the chi-square survival is exp(−x/2) at 2 degrees of
  freedom and exp(−x/2)(1 + x/2) at 4.
  """
  use ExUnit.Case, async: true

  alias LagrangeAdminWeb.WebExperimentLive.Stats

  @tag subject: "admin-console/FR-064/S1/published-figures"
  test "the spec's published figures" do
    assert four_places(Stats.wilson(100, 1000)) == {0.0829, 0.1202}
    assert four_places(Stats.wilson(130, 1000)) == {0.1106, 0.1523}
    assert Float.round(Stats.two_proportion(100, 1000, 130, 1000), 4) == 0.0355
    assert Stats.sample_ratio([1000, 1000], [5000, 5000]) >= 0.001
  end

  @tag subject: "admin-console/FR-064/S2/ratio-mismatch"
  test "a 1000 to 1200 split of 5000/5000 is a ratio mismatch" do
    assert Stats.sample_ratio([1000, 1200], [5000, 5000]) < 0.001
  end

  @tag subject: "admin-console/FR-064/S2/closed-form-rows"
  test "closed-form rows" do
    rows = [
      {:wilson_zero, Stats.wilson(0, 50) |> elem(1), 1.96 ** 2 / (50 + 1.96 ** 2)},
      {:srm_three, Stats.sample_ratio([1100, 1000, 900], [3334, 3333, 3333]),
       :math.exp(-chi2([1100, 1000, 900], [3334, 3333, 3333]) / 2)},
      {:srm_five, Stats.sample_ratio([210, 190, 205, 195, 200], [2000, 2000, 2000, 2000, 2000]),
       chi2([210, 190, 205, 195, 200], [2000, 2000, 2000, 2000, 2000])
       |> then(&(:math.exp(-&1 / 2) * (1 + &1 / 2)))}
    ]

    for {row, actual, expected} <- rows,
        do: assert_in_delta(actual, expected, 1.0e-9, "#{row}: #{actual} != #{expected}")
  end

  test "an empty arm has no figures" do
    assert Stats.wilson(0, 0) == nil
    assert Stats.two_proportion(0, 0, 1, 10) == nil
    assert Stats.sample_ratio([0, 0], [5000, 5000]) == nil
  end

  defp four_places({low, high}), do: {Float.round(low, 4), Float.round(high, 4)}

  defp chi2(counts, weights) do
    total = Enum.sum(counts)

    counts
    |> Enum.zip(weights)
    |> Enum.map(fn {c, w} ->
      (c - total * w / Enum.sum(weights)) ** 2 / (total * w / Enum.sum(weights))
    end)
    |> Enum.sum()
  end
end
