defmodule Lagrange.Accounts.Invitation.Refused do
  @moduledoc """
  Why an invitation was not accepted.

  The reason is a field, so callers tell refusals apart without matching on
  prose ("was I too late, or did somebody already use this?"):

      {:error, %Ash.Error.Invalid{errors: [%Refused{reason: :expired}]}}

  `Lagrange.Accounts.Invitation.refusal/1` is the supported way to pull it out.

  An inactive organization's reason reuses `t:Lagrange.Scope.scope_error/0`
  verbatim (`:tenant_suspended`, `:tenant_offboarding`,
  `:tenant_provisioning`, `:tenant_not_found`), as `Lagrange.Accounts.Binding`
  does.
  """
  @moduledoc tier: :internal
  use Splode.Error, fields: [:reason, :invitation_id], class: :invalid

  @type reason :: :already_accepted | :superseded | :expired | Lagrange.Scope.scope_error()

  @impl true
  def message(%{reason: :already_accepted}),
    do: "this invitation has already been accepted"

  # The invitee is told a newer link exists, so they look
  # for it rather than ask to be invited again.
  def message(%{reason: :superseded}),
    do: "This invitation was replaced by a newer one. Check your mail for the new link."

  def message(%{reason: :expired}),
    do: "this invitation has expired"

  def message(%{reason: :tenant_not_found}),
    do: "the organization this invitation names no longer exists"

  def message(%{reason: reason}),
    do: "this organization is not accepting members (#{reason})"
end
