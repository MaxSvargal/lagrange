defmodule Lagrange.Engine.IdsTest do
  @moduledoc """
  `engine/FR-435`: `Ids.bounds/2` brackets every UUIDv7 created
  inside its range and none created outside it.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Engine.Ids

  @epoch_ms 1_700_000_000_000

  defp at(ms), do: DateTime.from_unix!(ms * 1_000 + Enum.random(0..999), :microsecond)

  defp within?(id, {floor, ceiling}), do: id >= floor and id <= ceiling

  @tag subject: "Lagrange.Engine.Ids#range"
  property "an id created inside the range is within its bounds, one outside is not" do
    check all(
            from <- integer(@epoch_ms..(@epoch_ms + 1_000_000)),
            span <- integer(0..5_000),
            offset <- integer(0..span),
            before <- integer(1..5_000),
            later <- integer(1..5_000)
          ) do
      bounds = Ids.bounds(at(from), at(from + span))

      assert within?(Ash.UUIDv7.generate(at(from + offset)), bounds)
      assert within?(Ash.UUIDv7.generate(at(from)), bounds)
      assert within?(Ash.UUIDv7.generate(at(from + span)), bounds)
      refute within?(Ash.UUIDv7.generate(at(from - before)), bounds)
      refute within?(Ash.UUIDv7.generate(at(from + span + later)), bounds)
    end
  end
end
