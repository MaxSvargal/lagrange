defmodule Lagrange.Tenancy.Validations.WithinFoundingBound do
  @moduledoc """
  Refuses to insert a tenant row that would take an account past
  `Lagrange.Tenancy.FoundingBound`. `:provision` is the only inserting action, so
  this covers every founding path. `Lagrange.Accounts.OrganizationCreation` asks
  first only to word the refusal for a person.

  Does not close the concurrent-provision race (see `FoundingBound`). Passes
  when `created_by_id` is `nil`: there is no account to bound.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Tenancy.FoundingBound

  @impl true
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.get_argument_or_attribute(changeset, :created_by_id) do
      nil ->
        :ok

      account_id ->
        check(account_id)
    end
  end

  defp check(account_id) do
    case FoundingBound.room_for_one?(account_id) do
      :ok ->
        :ok

      {:refused, :organization_limit_reached} ->
        {:error,
         field: :created_by_id,
         message: "has already founded the most organizations one account may found (%{bound})",
         vars: [bound: FoundingBound.max()]}

      # Fails closed: an unreadable count is not evidence of room.
      {:error, _error} ->
        {:error,
         field: :created_by_id,
         message: "could not be counted, so the founding bound cannot be established"}
    end
  end

  # No `atomic/3`: it reads other rows, so an atomic-only update should fail
  # loudly rather than skip a security bound.
end
