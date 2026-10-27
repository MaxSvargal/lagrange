defmodule Lagrange.Engine.Changes.RecordEstimate do
  @moduledoc """
  Writes a call's estimate on its stage (`agents/FR-424`): the basis map,
  with the amount under `estimate_usd`, as JSON-safe strings and numbers.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    amount = Ash.Changeset.get_argument(changeset, :amount_usd)

    basis =
      changeset
      |> Ash.Changeset.get_argument(:basis)
      |> Map.new(fn {key, value} -> {to_string(key), json(value)} end)
      |> Map.put("estimate_usd", json(amount))

    Ash.Changeset.force_change_attribute(changeset, :estimate_basis, basis)
  end

  defp json(%Decimal{} = decimal), do: Decimal.to_string(decimal, :normal)

  defp json(value) when is_atom(value) and not is_nil(value) and not is_boolean(value),
    do: Atom.to_string(value)

  defp json(value), do: value
end
