defmodule Lagrange.Accounts.DomainJoining do
  @moduledoc """
  Which organizations a signed-in person may join by their email domain, and
  the one act of theirs that joins one.

  A person is offered an organization when every one of these holds:

    1. their address is **confirmed**;
    2. the organization holds a claim on **exactly** their address's domain
       that is both **verified** and **joining-enabled**;
    3. the organization is **active**;
    4. they were **not withdrawn** from it (`Lagrange.Accounts.JoinExclusion`);
    5. they are not already a member.

  `offers_for/1` reads; only `join/2`, from the person's own press, writes.
  `join/2` re-derives the offer rather than trusting the id it is handed.

  Reads run `authorize?: false`: the person is in no organization yet, so the
  rule above is the authorization. The grant names the person as actor so the
  audit event names them.
  """
  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.JoinExclusion
  alias Lagrange.Accounts.User
  alias Lagrange.Tenancy.Tenant

  @type offer :: %{tenant_id: Ash.UUID.t(), name: String.t()}

  @doc "The organizations `user` may join now, by name. `[]` for an unconfirmed address."
  @spec offers_for(User.t()) :: [offer()]
  def offers_for(%User{confirmed_at: nil}), do: []

  def offers_for(%User{} = user) do
    with {:ok, claims} <-
           Accounts.joinable_email_domain_claims(email_domain(user), authorize?: false),
         ids = claims |> Enum.map(& &1.tenant_id) |> Enum.uniq(),
         {:ok, closed} <- closed_to(user, ids),
         {:ok, tenants} <- open_tenants(ids, closed) do
      Enum.map(tenants, &%{tenant_id: &1.id, name: &1.name})
    else
      _unreadable -> []
    end
  end

  @doc """
  Grants `user` membership in `tenant_id` if, and only if, `offers_for/1`
  would offer it now. `{:error, :not_offered}` otherwise, with nothing written.
  """
  @spec join(User.t(), Ash.UUID.t()) ::
          {:ok, Accounts.Membership.t()} | {:error, :not_offered} | {:error, term()}
  def join(%User{} = user, tenant_id) when is_binary(tenant_id) do
    if Enum.any?(offers_for(user), &(&1.tenant_id == tenant_id)) do
      Accounts.grant_membership(user.id, tenant_id,
        actor: user,
        authorize?: false,
        context: %{granted_via: :domain}
      )
    else
      {:error, :not_offered}
    end
  end

  def join(%User{}, _tenant_id), do: {:error, :not_offered}

  defp email_domain(%User{email: email}) do
    email |> to_string() |> String.split("@") |> List.last() |> String.downcase()
  end

  defp open_tenants([], _closed), do: {:ok, []}

  defp open_tenants(ids, closed) do
    Tenant
    |> Ash.Query.filter(id in ^ids and id not in ^closed and state == :active)
    |> Ash.Query.sort(name: :asc)
    |> Ash.read(authorize?: false)
  end

  # The organizations among `ids` this person is already in, or was withdrawn
  # from. Two reads, each bounded by `ids`.
  defp closed_to(_user, []), do: {:ok, []}

  defp closed_to(user, ids) do
    with {:ok, memberships} <- Accounts.memberships_for_user(user.id, authorize?: false),
         {:ok, exclusions} <-
           JoinExclusion
           |> Ash.Query.filter(user_id == ^user.id and tenant_id in ^ids)
           |> Ash.read(authorize?: false) do
      {:ok, Enum.map(memberships, & &1.tenant_id) ++ Enum.map(exclusions, & &1.tenant_id)}
    end
  end
end
