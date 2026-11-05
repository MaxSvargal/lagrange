defmodule Lagrange.Observability.Objectives do
  @moduledoc """
  Judges alert rules against the rollups (`observability/FR-005`):
  each window's burn, the budget left over 30 days, and the firing and
  resolving of `Lagrange.Observability.Alert`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Observability.Alert
  alias Lagrange.Observability.AlertRule
  alias Lagrange.Observability.Rollup

  @budget_window 30 * 24 * 3_600

  @type judged :: %{
          rule: AlertRule.t(),
          firing?: boolean(),
          fast_burn: float(),
          slow_burn: float()
        }

  @doc """
  Judges each rule at `now:` and moves its alert: firing when both windows
  of one burn exceed it, resolved when no burn does.
  """
  @spec evaluate([AlertRule.t()], keyword()) :: [judged()]
  def evaluate(rules, opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    alerts = Map.new(Ash.read!(Alert, authorize?: false), &{&1.rule, &1})

    Enum.map(rules, fn rule ->
      judged = judge(rule, now)
      transition(Map.get(alerts, rule.name), judged, now)
      judged
    end)
  end

  @doc "A rule's burns at `now`, and whether it fires."
  @spec judge(AlertRule.t(), DateTime.t()) :: judged()
  def judge(%AlertRule{windows: windows} = rule, now) do
    burns =
      Enum.map(windows, fn window ->
        {burn(rule, window.long, now), burn(rule, window.short, now), window.burn}
      end)

    [fast | rest] = burns ++ [{0.0, 0.0, 0.0}, {0.0, 0.0, 0.0}]

    %{
      rule: rule,
      firing?: Enum.any?(burns, fn {long, short, limit} -> long > limit and short > limit end),
      fast_burn: elem(fast, 1),
      slow_burn: rest |> hd() |> elem(1)
    }
  end

  @doc "The share of the 30-day budget left, from 1.0 (untouched) down."
  @spec budget_left(AlertRule.t(), DateTime.t()) :: float()
  def budget_left(%AlertRule{budget: budget} = rule, now) when budget > 0,
    do: 1.0 - bad_ratio(rule, @budget_window, now) / budget

  def budget_left(_rule, _now), do: 1.0

  @doc "How fast `rule` spends its budget over the `seconds` before `now`: 1.0 spends it exactly."
  @spec burn(AlertRule.t(), pos_integer(), DateTime.t()) :: float()
  def burn(%AlertRule{objective: {:below, limit}} = rule, seconds, now) do
    case rows(rule.metric, seconds, now) do
      [] -> 0.0
      rows -> (rows |> Enum.map(&(&1.value || 0.0)) |> Enum.min()) / limit
    end
  end

  def burn(%AlertRule{budget: budget} = rule, seconds, now) when budget > 0,
    do: bad_ratio(rule, seconds, now) / budget

  def burn(_rule, _seconds, _now), do: 0.0

  defp bad_ratio(%AlertRule{objective: {:success, _ratio}} = rule, seconds, now) do
    errors = rule.metric |> rows(seconds, now) |> Enum.map(& &1.count) |> Enum.sum()
    total = rule.target |> Kernel.<>(".count") |> rows(seconds, now) |> Enum.map(& &1.count)
    ratio(errors, Enum.sum(total))
  end

  defp bad_ratio(%AlertRule{objective: {_percentile, threshold}} = rule, seconds, now) do
    rows = rows(rule.metric, seconds, now)

    bad =
      for row <- rows,
          {count, index} <- Enum.with_index(row.buckets),
          index >= length(row.bounds) or Enum.at(row.bounds, index) > threshold,
          reduce: 0,
          do: (acc -> acc + count)

    ratio(bad, rows |> Enum.map(& &1.count) |> Enum.sum())
  end

  defp ratio(_bad, 0), do: 0.0
  defp ratio(bad, total), do: bad / total

  defp rows(metric, seconds, now) do
    since = DateTime.add(now, -seconds, :second)

    Rollup
    |> Ash.Query.filter(metric == ^metric and minute >= ^since and minute < ^now)
    |> Ash.read!(authorize?: false)
  end

  @doc false
  def transition(nil, %{firing?: true} = judged, now), do: fire(judged, now)

  def transition(%Alert{state: :resolved}, %{firing?: true} = judged, now),
    do: fire(judged, now)

  def transition(%Alert{state: :firing} = alert, %{firing?: true} = judged, _now),
    do: Lagrange.Observability.observe_alert!(alert, %{burn: judged.fast_burn}, authorize?: false)

  def transition(%Alert{state: :firing} = alert, %{firing?: false} = judged, now),
    do:
      Lagrange.Observability.resolve_alert!(
        alert,
        %{burn: judged.fast_burn, resolved_at: now},
        authorize?: false
      )

  def transition(_alert, _judged, _now), do: :ok

  defp fire(judged, now),
    do:
      Lagrange.Observability.fire_alert!(
        %{rule: judged.rule.name, resolves: :condition, burn: judged.fast_burn, fired_at: now},
        authorize?: false
      )
end
