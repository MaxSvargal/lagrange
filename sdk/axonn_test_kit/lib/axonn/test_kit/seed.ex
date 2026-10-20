defmodule Axonn.TestKit.Seed do
  @moduledoc """
  Rows for a test without walking the actions that make them in production
  (`testing/FR-055`): every attribute a row cannot be saved without gets a
  sample value, the test's own values go over them, and the row is written
  through `Ash.Seed`, so no action, change or policy runs.
  """

  @doc "Writes one `resource` row with `attrs` over a sample of each required attribute."
  @spec seed!(Ash.Resource.t(), map() | keyword()) :: Ash.Resource.record()
  def seed!(resource, attrs \\ %{}) do
    Ash.Seed.seed!(resource, Map.merge(required(resource), Map.new(attrs)))
  end

  @doc false
  @spec required(Ash.Resource.t()) :: map()
  def required(resource) do
    for attribute <- Ash.Resource.Info.public_attributes(resource),
        required?(attribute),
        into: %{},
        do: {attribute.name, sample(attribute)}
  end

  defp required?(%{allow_nil?: false, default: nil, generated?: false, primary_key?: false}),
    do: true

  defp required?(_optional), do: false

  defp sample(%{type: Ash.Type.Atom, constraints: constraints}),
    do: hd(constraints[:one_of] || [:sample])

  defp sample(%{type: type}), do: value(type)

  defp value(Ash.Type.Integer), do: 1
  defp value(Ash.Type.Float), do: 1.5
  defp value(Ash.Type.Decimal), do: Decimal.new("1.5")
  defp value(Ash.Type.Boolean), do: true
  defp value(Ash.Type.Date), do: ~D[2026-01-01]
  defp value(Ash.Type.UtcDatetime), do: ~U[2026-01-01 00:00:00Z]
  defp value(Ash.Type.UtcDatetimeUsec), do: ~U[2026-01-01 00:00:00.000000Z]
  defp value(_text), do: "Sample"
end
