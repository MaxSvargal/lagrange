defmodule Lagrange.Accounts.OrganizationCreation.Refused do
  @moduledoc """
  Why an organization was not created.

  Like `Lagrange.Accounts.Invitation.Refused`, the reason is a field, so callers
  never match on prose:

      {:error, %Ash.Error.Invalid{errors: [%Refused{reason: :name_taken}]}}

  `Lagrange.Accounts.OrganizationCreation.refusal/1` is the supported way to pull
  it out.

  `:name_taken` is the security boundary: entering whatever row holds a name
  would let anyone join an organization by guessing its name. Names are unique
  per founder (`tenancy/FR-013`), so a submission only ever meets its own
  founder's rows; another account's name is never reported as in use.

  Suspended or offboarded organizations are refused with `Lagrange.Scope`'s own
  reasons, unchanged.
  """
  @moduledoc tier: :internal
  use Splode.Error, fields: [:reason, :name], class: :invalid

  @type reason ::
          :name_required
          | :name_too_long
          | :name_invalid_characters
          | :name_taken
          | :name_recovering
          | :not_authenticated
          | :organization_limit_reached
          | :organization_provisioning
          | Lagrange.Scope.scope_error()

  @impl true
  def message(%{reason: :name_required}),
    do: "an organization needs a name"

  def message(%{reason: :name_too_long}),
    do:
      "an organization name may be at most " <>
        "#{Lagrange.Accounts.OrganizationCreation.name_max_length()} characters"

  def message(%{reason: :name_invalid_characters}),
    do: "an organization name may not contain control or formatting characters"

  def message(%{reason: :name_taken}),
    do: "that name is already in use by another organization"

  def message(%{reason: :name_recovering}),
    do:
      "that name is held by an organization whose setup never finished, and comes free " <>
        "automatically within #{Lagrange.Tenancy.stranded_sweep_minutes()} minutes"

  def message(%{reason: :not_authenticated}),
    do: "an organization is created by an account, and no account is acting"

  def message(%{reason: :organization_limit_reached}),
    do:
      "this account has already created the most organizations it may create " <>
        "(#{Lagrange.Accounts.OrganizationCreation.organizations_per_account()})"

  def message(%{reason: :organization_provisioning}),
    do: "that organization is still being prepared — try again in a moment"

  def message(%{reason: :tenant_not_found}),
    do: "the organization no longer exists"

  def message(%{reason: reason}),
    do: "this organization is not accepting members (#{reason})"
end
