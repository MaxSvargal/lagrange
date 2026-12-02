defmodule LagrangeMedia.Cost do
  @moduledoc """
  What a media request costs in the provider's own unit (`model-access/FR-049`):
  seconds, characters, tokens or images, and how many. The caller prices it.
  """
  @moduledoc tier: :public

  @type t :: %__MODULE__{unit: atom(), count: non_neg_integer()}

  @enforce_keys [:unit, :count]
  defstruct [:unit, :count]

  @doc "A cost of `count` `unit`s."
  @spec new(atom(), non_neg_integer()) :: t()
  def new(unit, count) when is_atom(unit) and is_integer(count) and count >= 0,
    do: %__MODULE__{unit: unit, count: count}
end
