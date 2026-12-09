defmodule LagrangeAdminWeb.WebExperimentLive.Stats do
  @moduledoc """
  The figures of the web experiments page (`admin-console/FR-064`): the
  Wilson interval at z 1.96, the pooled two-proportion z-test and the
  chi-square sample ratio test.
  """
  @moduledoc tier: :internal, facade: "LagrangeAdminWeb.WebExperimentLive"

  @z 1.96

  @doc "The 95% Wilson interval of `successes` out of `trials`, as fractions."
  @spec wilson(non_neg_integer(), non_neg_integer()) :: {float(), float()} | nil
  def wilson(_successes, 0), do: nil

  def wilson(successes, trials) do
    p = successes / trials
    z2 = @z * @z
    center = (p + z2 / (2 * trials)) / (1 + z2 / trials)
    half = @z * :math.sqrt(p * (1 - p) / trials + z2 / (4 * trials * trials)) / (1 + z2 / trials)
    {max(center - half, 0.0), min(center + half, 1.0)}
  end

  @doc "The two-sided p of the pooled two-proportion z-test of `x1/n1` against `x2/n2`."
  @spec two_proportion(non_neg_integer(), non_neg_integer(), non_neg_integer(), non_neg_integer()) ::
          float() | nil
  def two_proportion(x1, n1, x2, n2) when n1 > 0 and n2 > 0 do
    pooled = (x1 + x2) / (n1 + n2)
    se = :math.sqrt(pooled * (1 - pooled) * (1 / n1 + 1 / n2))

    if se == 0.0,
      do: 1.0,
      else: :math.erfc(abs(x1 / n1 - x2 / n2) / se / :math.sqrt(2))
  end

  def two_proportion(_x1, _n1, _x2, _n2), do: nil

  @doc "The p of the chi-square test that `counts` follow `weights`, with k−1 degrees of freedom."
  @spec sample_ratio([non_neg_integer()], [non_neg_integer()]) :: float() | nil
  def sample_ratio(counts, weights) do
    total = Enum.sum(counts)
    weight = Enum.sum(weights)

    if total == 0 or length(counts) < 2 do
      nil
    else
      chi2 =
        counts
        |> Enum.zip(weights)
        |> Enum.reduce(0.0, fn {count, w}, sum ->
          expected = total * w / weight
          if expected > 0, do: sum + (count - expected) ** 2 / expected, else: sum
        end)

      survival(chi2, length(counts) - 1)
    end
  end

  defp survival(chi2, 1), do: :math.erfc(:math.sqrt(chi2 / 2))
  defp survival(chi2, df), do: max(1.0 - lower_gamma(df / 2, chi2 / 2), 0.0)

  defp lower_gamma(_a, x) when x <= 0, do: 0.0

  defp lower_gamma(a, x) do
    sum = series(a, x, 1 / a, 1 / a, 1)
    min(:math.exp(a * :math.log(x) - x - log_gamma(a)) * sum, 1.0)
  end

  defp series(a, x, term, sum, n) do
    term = term * x / (a + n)

    if term < sum * 1.0e-15 or n > 10_000,
      do: sum + term,
      else: series(a, x, term, sum + term, n + 1)
  end

  defp log_gamma(1.0), do: 0.0
  defp log_gamma(0.5), do: :math.log(:math.sqrt(:math.pi()))
  defp log_gamma(a), do: :math.log(a - 1) + log_gamma(a - 1)
end
