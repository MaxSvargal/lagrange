defmodule Lagrange.Engine.Evals.Experiments.Guardrails do
  @moduledoc """
  The guardrail verdict on a running experiment (`agents/FR-283`),
  pure over its figures: a sample-ratio pause, a guardrail stop, or nothing.

  Each rate is a per-project mean. A guardrail is breached only when the lower
  edge of an always-valid confidence sequence (the normal-mixture bound, at
  `alpha` 0.05, tuned to `min_runs_per_arm`) on treatment minus control passes
  its threshold.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Evals.Experiments.Figures

  @alpha 0.05
  @srm_critical [10.828, 13.816, 16.266, 18.467, 20.515, 22.458, 24.322, 26.124, 27.877, 29.588]
  @srm_z 3.090
  @rates [:wall_rate, :failure_rate]

  @type verdict :: :ok | {:pause, :sample_ratio, map()} | {:stop, atom(), map()}

  @doc """
  The verdict for `experiment` with `arms` (control first), the projects'
  `figures` per arm id (`Figures.for_arms/1`) and the assignment counts per
  arm id.
  """
  @spec check(map(), [map()], %{Ash.UUID.t() => [Figures.project()]}, %{
          Ash.UUID.t() => non_neg_integer()
        }) :: verdict()
  def check(experiment, arms, figures, counts) do
    with :ok <- sample_ratio(arms, counts) do
      guardrails(experiment, arms, figures)
    end
  end

  @doc "The chi-square of the assignments against the arm weights, and its degrees of freedom."
  @spec chi_square([map()], map()) :: {float(), non_neg_integer()} | nil
  def chi_square(arms, counts) do
    total = Enum.sum(Enum.map(arms, &Map.get(counts, &1.id, 0)))
    weight = Enum.sum(Enum.map(arms, & &1.weight))
    expected = Enum.map(arms, &{Map.get(counts, &1.id, 0), total * &1.weight / weight})

    if length(arms) > 1 and weight > 0 and Enum.all?(expected, fn {_o, e} -> e >= 5 end) do
      {Enum.sum(Enum.map(expected, fn {o, e} -> (o - e) * (o - e) / e end)), length(arms) - 1}
    end
  end

  defp sample_ratio(arms, counts) do
    case chi_square(arms, counts) do
      {chi, df} ->
        if chi > critical(df) do
          {:pause, :sample_ratio,
           %{
             "chi_square" => Float.round(chi, 3),
             "critical" => critical(df),
             "assignments" => Map.new(arms, &{&1.key, Map.get(counts, &1.id, 0)}),
             "weights" => Map.new(arms, &{&1.key, &1.weight})
           }}
        else
          :ok
        end

      nil ->
        :ok
    end
  end

  defp critical(df) when df <= length(@srm_critical), do: Enum.at(@srm_critical, df - 1)

  defp critical(df) do
    term = 1 - 2 / (9 * df) + @srm_z * :math.sqrt(2 / (9 * df))
    df * term * term * term
  end

  defp guardrails(experiment, arms, figures) do
    if enough?(experiment, arms, figures) do
      experiment
      |> readings(arms, figures)
      |> Enum.find_value(:ok, fn reading ->
        if reading.valid? and breached?(reading.code, reading.lower, reading.threshold) do
          {:stop, reading.code, facts(reading)}
        end
      end)
    else
      :ok
    end
  end

  @doc "Whether every arm has `min_runs_per_arm` finished runs, so a bound may be read."
  @spec enough?(map(), [map()], %{Ash.UUID.t() => [Figures.project()]}) :: boolean()
  def enough?(experiment, arms, figures),
    do: Enum.all?(arms, &(runs(figures, &1) >= experiment.min_runs_per_arm))

  @doc """
  Each treatment arm's reading of each guardrail against control: both
  values, the threshold, the lower edge of the bound, and whether both arms
  have the projects to read it. The guardrail stop and the experiment page
  read the same numbers.
  """
  @spec readings(map(), [map()], %{Ash.UUID.t() => [Figures.project()]}) :: [map()]
  def readings(experiment, arms, figures) do
    case Enum.split_with(arms, & &1.control?) do
      {[control], treatments} ->
        control_rows = Map.get(figures, control.id, [])

        Enum.flat_map(treatments, fn arm ->
          breach(experiment, arm, Map.get(figures, arm.id, []), control, control_rows)
        end)

      _no_single_control ->
        []
    end
  end

  defp runs(figures, arm), do: figures |> Map.get(arm.id, []) |> Enum.map(& &1.runs) |> Enum.sum()

  defp breach(experiment, arm, rows, control, control_rows) do
    rho2 = rho2(experiment.min_runs_per_arm)

    rates =
      Enum.map(@rates, fn rate ->
        t = summary(rows, &per_project(&1, rate), rho2)
        c = summary(control_rows, &per_project(&1, rate), rho2)
        {rate, t, c, threshold(experiment, rate), t.mean - c.mean - combined(t.radius, c.radius)}
      end)

    t = summary(rows, & &1.median_cost, rho2)
    c = summary(control_rows, & &1.median_cost, rho2)
    k = threshold(experiment, :cost_ratio)
    cost = {:cost_ratio, t, c, k, t.mean - k * c.mean - combined(t.radius, k * c.radius)}

    Enum.map(rates ++ [cost], fn {code, t, c, threshold, lower} ->
      %{
        code: code,
        arm: arm,
        control: control,
        treatment: t,
        control_summary: c,
        threshold: threshold,
        lower: lower,
        valid?: valid?(t, c)
      }
    end)
  end

  defp breached?(:cost_ratio, lower, _ratio), do: lower > 0
  defp breached?(_rate, lower, threshold), do: lower > threshold

  defp valid?(t, c), do: t.projects >= 2 and c.projects >= 2

  defp per_project(row, :wall_rate), do: row.walled / row.runs
  defp per_project(row, :failure_rate), do: row.failed / row.runs

  defp threshold(experiment, name) do
    guardrails = experiment.guardrails || %{}
    value = Map.get(guardrails, to_string(name), Map.get(guardrails, name))
    value * 1.0
  end

  defp summary(rows, value, rho2) do
    values = Enum.map(rows, value)
    n = length(values)
    mean = if n > 0, do: Enum.sum(values) / n, else: 0.0
    %{mean: mean, projects: n, radius: radius(values, n, mean, rho2)}
  end

  defp radius(_values, n, _mean, _rho2) when n < 2, do: 0.0

  defp radius(values, n, mean, rho2) do
    variance = Enum.sum(Enum.map(values, &((&1 - mean) * (&1 - mean)))) / (n - 1)
    nr = n * rho2

    :math.sqrt(variance) *
      :math.sqrt(2 * (nr + 1) / (n * n * rho2) * :math.log(:math.sqrt(nr + 1) / @alpha))
  end

  defp rho2(min_runs) do
    l = -2 * :math.log(@alpha)
    (l + :math.log(l + 1)) / max(min_runs, 1)
  end

  defp combined(a, b), do: :math.sqrt(a * a + b * b)

  defp facts(%{code: code, arm: arm, control: control, treatment: t, control_summary: c} = r) do
    %{
      "guardrail" => to_string(code),
      "arm" => arm.key,
      "control" => control.key,
      "treatment_value" => Float.round(t.mean * 1.0, 4),
      "control_value" => Float.round(c.mean * 1.0, 4),
      "lower_bound" => Float.round(r.lower * 1.0, 4),
      "threshold" => r.threshold,
      "projects" => %{arm.key => t.projects, control.key => c.projects}
    }
  end
end
