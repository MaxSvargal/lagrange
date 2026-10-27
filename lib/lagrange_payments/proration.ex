defmodule LagrangePayments.Proration do
  @moduledoc """
  What an upgrade charges now (`design/FR-341`, design D6): the new price
  less the old for what is left of the period, rounded down to a minor
  unit, never below zero. A per-member price is for every seat.
  """

  @doc "The amount of `price` for `seats`: one seat unless the plan is per member."
  @spec amount(non_neg_integer(), pos_integer(), boolean()) :: non_neg_integer()
  def amount(price, seats, per_member?) when is_integer(price),
    do: if(per_member?, do: price * max(seats, 1), else: price)

  @doc "The upgrade charge from `old` to `new` with `remaining` of `period` seconds left."
  @spec upgrade(non_neg_integer(), non_neg_integer(), non_neg_integer(), pos_integer()) ::
          non_neg_integer()
  def upgrade(old, new, remaining, period) when period > 0 do
    remaining = remaining |> max(0) |> min(period)
    max(div((new - old) * remaining, period), 0)
  end
end
