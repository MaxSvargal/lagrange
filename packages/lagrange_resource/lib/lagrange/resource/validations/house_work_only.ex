defmodule Lagrange.Resource.Validations.HouseWorkOnly do
  @moduledoc """
  Runs the `house_work_validation` of `config :lagrange_resource,
  :operator_access`: an operator admits work in its house tenant only
  (`platform/FR-004`, `engine/FR-442`). `field:` names the tenant attribute.
  """
  use Ash.Resource.Validation

  @impl true
  def init(opts) do
    case Keyword.fetch(opts, :field) do
      {:ok, field} when is_atom(field) -> {:ok, opts}
      _other -> {:error, "field is required"}
    end
  end

  @impl true
  def validate(changeset, opts, context), do: validation().validate(changeset, opts, context)

  @impl true
  def atomic(changeset, opts, context), do: validation().atomic(changeset, opts, context)

  defp validation, do: Lagrange.Resource.operator_access(:house_work_validation)
end
