defmodule Lagrange.Accounts.Checks.ActorIsMemberOfClaimsOrganization do
  @moduledoc """
  Passes when the actor holds a grant in the organization **the email domain
  claim under change belongs to**.

  Same shape as `ActorIsMemberOfMembershipsOrganization`: the organization is
  read off `changeset.data` so the caller cannot supply it.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.EmailDomainClaim
  alias Lagrange.Accounts.User

  @impl true
  def describe(_opts), do: "actor is a member of the organization this claim belongs to"

  @impl true
  def match?(%User{} = actor, %{subject: %Ash.Changeset{data: data}}, _opts) do
    case data do
      %EmailDomainClaim{tenant_id: tenant_id} when is_binary(tenant_id) ->
        Binding.member?(actor, tenant_id)

      _other ->
        false
    end
  end

  def match?(_actor, _context, _opts), do: false
end
