defmodule Lagrange.Engine.Ids do
  @moduledoc """
  The smallest and largest UUIDv7 of a time range, so a creation-time window
  over a UUIDv7-keyed table is an id range on its primary key (`engine/FR-435`).
  Exact to the millisecond.
  """
  @moduledoc tier: :internal

  import Kernel, except: [floor: 1]

  @doc """
  `{floor, ceiling}`: every UUIDv7 created from `from`'s millisecond through
  `to`'s sorts within them, inclusive.
  """
  @spec bounds(DateTime.t(), DateTime.t()) :: {Ecto.UUID.t(), Ecto.UUID.t()}
  def bounds(%DateTime{} = from, %DateTime{} = to), do: {floor(from), ceiling(to)}

  @doc "The smallest UUIDv7 of `at`'s millisecond."
  @spec floor(DateTime.t()) :: Ecto.UUID.t()
  def floor(%DateTime{} = at), do: build(millis(at), 0, 0)

  @doc "The largest UUIDv7 of `at`'s millisecond."
  @spec ceiling(DateTime.t()) :: Ecto.UUID.t()
  def ceiling(%DateTime{} = at), do: build(millis(at), 0xFFF, 0x3FFFFFFFFFFFFFFF)

  defp millis(at), do: DateTime.to_unix(at, :millisecond)

  defp build(millis, rand_a, rand_b),
    do: Ecto.UUID.cast!(<<millis::48, 7::4, rand_a::12, 2::2, rand_b::62>>)
end
