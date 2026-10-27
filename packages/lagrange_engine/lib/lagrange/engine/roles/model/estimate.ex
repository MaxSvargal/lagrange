defmodule Lagrange.Engine.Roles.Model.Estimate do
  @moduledoc """
  What one model call may cost at most (`agents/FR-424`): its resolved turns,
  times the most tokens a turn may produce, times its tier's price per token.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.Resolved
  alias Lagrange.Engine.Models

  @type basis :: %{
          max_turns: pos_integer(),
          max_tokens_per_turn: pos_integer(),
          usd_per_token: Decimal.t(),
          tier: atom()
        }

  @spec of(Resolved.t()) :: {Decimal.t(), basis()}
  def of(%Resolved{} = resolved) do
    tier = if resolved.tier in Models.tiers(), do: resolved.tier, else: :reasoning
    turns = resolved.max_turns || Defaults.ceiling(resolved.subject)
    per_turn = Models.max_tokens_per_turn(tier)
    price = Models.usd_per_token(tier)

    basis = %{max_turns: turns, max_tokens_per_turn: per_turn, usd_per_token: price, tier: tier}
    {Decimal.mult(Decimal.new(turns * per_turn), price), basis}
  end

  @doc "The price of one turn: no reservation below it can buy a call."
  @spec one_turn(atom() | nil) :: Decimal.t()
  def one_turn(tier) do
    tier = if tier in Models.tiers(), do: tier, else: :reasoning
    Decimal.mult(Decimal.new(Models.max_tokens_per_turn(tier)), Models.usd_per_token(tier))
  end
end
