defmodule Axonn.Platform.TestSupport.Generators.Accounts do
  @moduledoc """
  Accounts fixtures: actors, users and memberships (`testing/FR-005`).

  Every identity attribute uses `System.unique_integer([:positive])`, so
  concurrent tests never collide on a unique constraint.
  """
  use Ash.Generator

  alias Axonn.Platform.TestSupport.Generators.Tenancy

  @doc "An actor permitted to drive tenant lifecycle actions."
  def platform_admin(overrides \\ %{}) do
    Map.merge(%{id: Ash.UUID.generate(), platform_admin?: true}, overrides)
  end

  @doc "An actor with no platform privileges, for negative authorization tests."
  def normal_actor(overrides \\ %{}) do
    Map.merge(%{id: Ash.UUID.generate(), platform_admin?: false}, overrides)
  end

  @doc """
  A user registered through `:register_with_password`, and its password.

  Returns `{user, password}`: the resource never gives the password back.
  """
  @spec user(keyword()) :: {Axonn.Accounts.User.t(), String.t()}
  def user(opts \\ []) do
    email = opts[:email] || "user-#{System.unique_integer([:positive])}@example.test"
    password = opts[:password] || "correct-horse-battery-staple"

    user =
      Axonn.Accounts.User
      |> Ash.Changeset.for_create(
        :register_with_password,
        %{email: email, password: password, password_confirmation: password},
        authorize?: false
      )
      |> Ash.create!()

    {user, password}
  end

  @doc "`user/1`, with its address already confirmed (`accounts/FR-017`)."
  @spec confirmed_user(keyword()) :: {Axonn.Accounts.User.t(), String.t()}
  def confirmed_user(opts \\ []) do
    {user, password} = user(opts)
    {Ash.Seed.update!(user, %{confirmed_at: DateTime.utc_now()}), password}
  end

  @doc """
  An account with a domain-join offer (`accounts/FR-013`): an active
  organization admitting a domain by a verified, joining claim, and a
  confirmed account at that domain with no membership. Returns
  `{tenant, user}`.
  """
  @spec domain_offer() :: {Axonn.Tenancy.Tenant.t(), Axonn.Accounts.User.t()}
  def domain_offer do
    domain = "d#{System.unique_integer([:positive])}.example.test"
    tenant = Tenancy.active_tenant()
    {claimant, _} = confirmed_user(email: "c#{System.unique_integer([:positive])}@#{domain}")
    membership(claimant, tenant)

    claim = Axonn.Accounts.claim_email_domain!(tenant.id, domain, actor: claimant)
    claim = Axonn.Accounts.mark_email_domain_verified!(claim, authorize?: false)
    Axonn.Accounts.set_domain_joining!(claim, true, actor: claimant)

    {user, _} = confirmed_user(email: "p#{System.unique_integer([:positive])}@#{domain}")
    {tenant, user}
  end

  @doc "Grants a user membership in an organization through `:grant`."
  @spec membership(Axonn.Accounts.User.t(), Axonn.Tenancy.Tenant.t() | Ash.UUID.t()) ::
          Axonn.Accounts.Membership.t()
  def membership(user, %Axonn.Tenancy.Tenant{id: tenant_id}), do: membership(user, tenant_id)

  def membership(user, tenant_id) when is_binary(tenant_id) do
    Axonn.Accounts.grant_membership!(user.id, tenant_id, authorize?: false)
  end
end
