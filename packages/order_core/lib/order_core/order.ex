defmodule OrderCore.Order do
  @moduledoc "A placed order: its lines, totals, state and what has been paid."

  defstruct [
    :id,
    :state,
    :buyer,
    :placed_at,
    :hold_until,
    :totals,
    :refund,
    lines: [],
    mode: :full,
    due: 0,
    paid: 0,
    received: 0,
    promo: nil,
    notes: [],
    keys: []
  ]

  @type t :: %__MODULE__{}
end
