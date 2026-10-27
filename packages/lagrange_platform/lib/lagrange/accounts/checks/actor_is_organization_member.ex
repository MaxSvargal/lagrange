defmodule Lagrange.Accounts.Checks.ActorIsOrganizationMember do
  @moduledoc """
  Passes when the actor holds a membership in the organization the request
  names: any member may invite, and sees their organization's roster and
  outstanding invitations.

  The organization arrives as input: the `tenant_id` attribute on a changeset
  for `invite`, and the `tenant_id` argument on a query for the two scoped
  reads. No row needs loading, hence a `SimpleCheck`.

  Not sufficient for withdrawal, where the caller does not name the
  organization; that is `ActorIsMemberOfMembershipsOrganization`'s question.

  It delegates to `Binding.member?/2`, which fails toward refusing: any error
  answers `false`.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.User

  @impl true
  def describe(_opts), do: "actor is a member of the organization the request names"

  @impl true
  def match?(%User{} = actor, %{subject: %Ash.Changeset{} = changeset}, _opts) do
    Binding.member?(actor, Ash.Changeset.get_attribute(changeset, :tenant_id))
  end

  # The read half: the guarded reads filter on `^arg(:tenant_id)`, so that
  # argument is the organization to ask about.
  def match?(%User{} = actor, %{subject: %Ash.Query{} = query}, _opts) do
    Binding.member?(actor, Ash.Query.get_argument(query, :tenant_id))
  end

  def match?(_actor, _context, _opts), do: false
end
