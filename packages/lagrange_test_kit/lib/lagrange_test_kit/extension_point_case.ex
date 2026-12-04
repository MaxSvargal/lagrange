defmodule LagrangeTestKit.ExtensionPointCase do
  @moduledoc """
  The contract test a contributor runs for its contribution to an extension
  point (`platform/FR-267`). `assert_contribution/1` fails, naming the point,
  unless the contribution validates, merges in its place in the order of
  `platform/FR-266`, and is in effect where the point is read.

  It takes `point:` (the declaration), `contributor:` (`:product`, `:host` or
  `{:extension, module}`), `contribution:`, `others:` (the other layers'
  contributions, default none) and `read:` (a function returning the value in
  effect where the point is read). `gather:` replaces
  `Lagrange.Extension.Points.gather/3`.
  """
  @moduledoc tier: :public

  import ExUnit.Assertions, only: [flunk: 1]

  @points Lagrange.Extension.Points

  @doc "Asserts the contribution is valid, in its place and in effect; returns the value read."
  @spec assert_contribution(keyword()) :: term()
  def assert_contribution(opts) do
    point = Map.new(Keyword.fetch!(opts, :point))
    contributor = Keyword.fetch!(opts, :contributor)
    contribution = Keyword.fetch!(opts, :contribution)
    others = Keyword.get(opts, :others, [])
    gather = Keyword.get(opts, :gather, &apply(@points, :gather, [&1, &2, &3]))
    name = Map.get(point, :name) || Map.fetch!(point, :id)

    expected =
      case gather.(point, others ++ [{contributor, contribution}], warn: fn _ -> :ok end) do
        {:ok, value} -> value
        {:error, message} -> flunk("extension point #{name}: #{message}")
      end

    actual = Keyword.fetch!(opts, :read).()

    unless in_effect?(point.merge, contribution, expected, actual) do
      flunk(
        "extension point #{name}: the #{label(contributor)} contribution " <>
          "#{inspect(contribution)} is not in effect where the point is read; " <>
          "read #{inspect(actual)}, expected #{inspect(expected)}"
      )
    end

    actual
  end

  defp in_effect?(:append, contribution, expected, actual) when is_list(actual) do
    mine = &(&1 in contribution)

    Enum.all?(contribution, &(&1 in actual)) and
      Enum.filter(actual, mine) == Enum.filter(expected, mine)
  end

  defp in_effect?(:merge, contribution, _expected, actual) when is_map(actual),
    do: Enum.all?(contribution, fn {key, value} -> Map.fetch(actual, key) == {:ok, value} end)

  defp in_effect?(:single, _contribution, expected, actual), do: actual == expected
  defp in_effect?(_merge, _contribution, _expected, _actual), do: false

  defp label({:extension, module}), do: "extension #{inspect(module)}"
  defp label(layer), do: to_string(layer)
end
