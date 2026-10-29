defmodule Lagrange.Tenancy.Validations.NotHouse do
  @moduledoc """
  Refuses a lifecycle or plan change on the house tenant.

  A validation rather than a policy: the platform-admin and operator bypasses
  skip every policy, and this rule holds for them too.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    if changeset.data.house? do
      {:error, field: :house?, message: "the house tenant cannot be changed this way"}
    else
      :ok
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)
end
