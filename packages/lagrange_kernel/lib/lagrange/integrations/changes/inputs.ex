defmodule Lagrange.Integrations.Changes.Inputs do
  @moduledoc """
  Settings are validated by the provider's schema and stored with its
  defaults; credentials, given as the `credentials` argument, may name only
  the provider's secret fields and are stored sealed (`platform/FR-292`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Integrations.Inputs

  @impl true
  def change(changeset, _opts, _context) do
    case Lagrange.Integrations.adapter(Ash.Changeset.get_attribute(changeset, :provider)) do
      {:ok, adapter} ->
        changeset
        |> settings(adapter)
        |> credentials(adapter)

      # The provider change names the refusal.
      {:error, _failure} ->
        changeset
    end
  end

  defp settings(changeset, adapter) do
    if changeset.action_type == :create or
         Ash.Changeset.changing_attribute?(changeset, :settings) do
      changeset
      |> Ash.Changeset.get_attribute(:settings)
      |> then(&Inputs.settings(adapter, &1))
      |> put(changeset, :settings)
    else
      changeset
    end
  end

  defp credentials(changeset, adapter) do
    case Ash.Changeset.fetch_argument(changeset, :credentials) do
      {:ok, credentials} ->
        adapter |> Inputs.credentials(credentials) |> put(changeset, :credentials)

      :error ->
        changeset
    end
  end

  defp put({:ok, value}, changeset, field),
    do: Ash.Changeset.force_change_attribute(changeset, field, value)

  defp put({:error, message}, changeset, field),
    do: Ash.Changeset.add_error(changeset, field: field, message: message)
end
