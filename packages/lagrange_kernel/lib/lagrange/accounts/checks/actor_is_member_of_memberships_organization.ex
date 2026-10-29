defmodule Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganization do
  @moduledoc """
  Passes when the actor holds a grant in the organization **the membership
  under change belongs to**: only a member of an organization ends a grant
  referencing it.

  Unlike `ActorIsOrganizationMember`, the organization is not input: the
  caller supplies a membership id, and the organization is a property of the
  persisted row. Checking only "actor is a member somewhere" would let a member
  of organization A withdraw a grant in organization B.

  The organization is read off `changeset.data`, the persisted row, which the
  caller cannot supply. A `SimpleCheck` because deciding needs a lookup of a
  different row (the actor's own grant), which a filter cannot express.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.Membership
  alias Lagrange.Accounts.User

  @impl true
  def describe(_opts), do: "actor is a member of the organization this membership belongs to"

  @impl true
  def match?(%User{} = actor, %{subject: %Ash.Changeset{data: data}}, _opts) do
    with %Membership{tenant_id: tenant_id} when is_binary(tenant_id) <- data do
      # One question on purpose: true only if the actor holds a grant in this
      # row's organization.
      Binding.member?(actor, tenant_id)
    else
      _ -> false
    end
  end

  # No changeset, or a changeset over something that is not a membership.
  # Refusing keeps an unexpected context from becoming an authorization.
  def match?(_actor, _context, _opts), do: false
end
