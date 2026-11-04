defmodule Lagrange.Engine.Invocations do
  @moduledoc """
  A stage's account read from its `Lagrange.Engine.Invocation` rows
  (`engine/FR-438/S3`).
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Engine.Invocation

  @summed [
    :input_tokens,
    :output_tokens,
    :cache_read_tokens,
    :cache_write_tokens,
    :turns,
    :tool_calls,
    :duration_ms
  ]

  @doc """
  Each stage's summed figures, keyed by stage id: a figure is `nil` when no
  row carries it, and `unreported?` is true when any row was not reported.
  A stage with no rows is absent.
  """
  @spec account([String.t()], keyword()) :: %{String.t() => map()}
  def account(stage_ids, opts) when is_list(stage_ids) do
    Invocation
    |> Ash.Query.filter(stage_id in ^stage_ids)
    |> Ash.read!(opts)
    |> Enum.group_by(& &1.stage_id)
    |> Map.new(fn {stage_id, rows} -> {stage_id, sum(rows)} end)
  end

  @doc """
  What the scope's tenant spent on executor calls since `since` (`:today`
  is midnight UTC): a replayed call spent nothing (`agents/FR-421/S4`).
  """
  @spec tenant_spend(Lagrange.Scope.t(), :today | DateTime.t()) :: Decimal.t()
  def tenant_spend(scope, :today),
    do: tenant_spend(scope, DateTime.new!(Date.utc_today(), ~T[00:00:00], "Etc/UTC"))

  def tenant_spend(scope, %DateTime{} = since) do
    Invocation
    |> Ash.Query.filter(origin != :replayed and inserted_at >= ^since and not is_nil(cost_usd))
    |> Ash.Query.select([:cost_usd])
    |> Ash.read!(scope: scope)
    |> Enum.reduce(Decimal.new(0), &Decimal.add(&1.cost_usd, &2))
  end

  defp sum(rows) do
    @summed
    |> Map.new(fn figure -> {figure, rows |> Enum.map(&Map.get(&1, figure)) |> total()} end)
    |> Map.put(:cost_usd, rows |> Enum.map(& &1.cost_usd) |> cost())
    |> Map.put(:unreported?, Enum.any?(rows, &(not &1.reported?)))
  end

  defp total(values) do
    case Enum.reject(values, &is_nil/1) do
      [] -> nil
      present -> Enum.sum(present)
    end
  end

  defp cost(values) do
    case Enum.reject(values, &is_nil/1) do
      [] -> nil
      present -> Enum.reduce(present, Decimal.new(0), &Decimal.add/2)
    end
  end
end
