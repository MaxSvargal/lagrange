defmodule Lagrange.Accounts.Binding do
  @moduledoc """
  Which organization a session may act in.

  The binding lives only in the session, never in a column on
  `Lagrange.Accounts.User`: one person may hold two concurrent sessions bound to two
  organizations. This module holds no state.

  `bind/2` refuses when no membership matches; it never falls back to another
  organization, which would turn a forbidden binding into a wrong one. Refusal
  reasons share `Lagrange.Scope`'s vocabulary:

    * `:not_a_member` — the organization exists and the user is not in it
    * `:no_memberships` — the user is in none at all
    * `:organization_not_chosen` — several, and the session named none
    * `:not_bound` — nothing in the session named an organization
    * `:tenant_not_found` / `:tenant_suspended` / `:tenant_provisioning` /
      `:tenant_offboarding` — `Lagrange.Scope`'s own, passed through unchanged
    * `:refused_by_product` / `:password_change_required` — the product's
      authority answered `admit/2` so (`accounts/FR-060`); asked only after
      the membership check, and never for an operator. A membership whose
      password is held answers `:password_change_required` before
      `admit/2` is asked (`accounts/FR-070`)

  Membership decides only whether a scope may be built; nothing here filters
  data. Every read fails toward refusing, and is authorized as the user, so a
  missing actor filters to zero rows.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Authority
  alias Lagrange.Accounts.Membership
  alias Lagrange.Accounts.Telemetry
  alias Lagrange.Accounts.User
  alias Lagrange.Scope
  alias Lagrange.Tenancy.Tenant

  @type refusal ::
          :not_a_member
          | :no_memberships
          | :organization_not_chosen
          | :not_bound
          | :refused_by_product
          | :password_change_required
          | Scope.scope_error()

  @type organization :: %{tenant_id: Ash.UUID.t(), name: String.t(), state: atom()}

  @doc """
  Is this user a member of this organization?

  Answers `false` for a missing user, an unreadable membership, or any error.
  No exception escapes.
  """
  @spec member?(User.t() | nil, Ash.UUID.t() | nil) :: boolean()
  def member?(%User{} = user, tenant_id) when is_binary(tenant_id) do
    case Accounts.membership_for(user.id, tenant_id, actor: user) do
      {:ok, nil} -> false
      {:ok, _membership} -> true
      {:error, _reason} -> false
    end
  end

  def member?(_user, _tenant_id), do: false

  @doc """
  Builds the scope for a session bound to `tenant_id`, or refuses.

  The membership check runs before `Lagrange.Scope` is asked for anything, so a
  non-membered organization never produces a scope by any path.

  Emits `[:lagrange, :accounts, :binding, :refused]` on every refusal, but nothing
  on success: this runs on every mount and reconnect, which would count
  reconnections as bindings.
  """
  @spec bind(User.t() | nil, Ash.UUID.t() | nil) :: {:ok, Scope.t()} | {:error, refusal()}
  def bind(user, tenant_id)

  def bind(%User{} = user, tenant_id) when is_binary(tenant_id) do
    with :ok <- verify(user, tenant_id) do
      case Scope.for_tenant(tenant_id, actor: user) do
        {:ok, scope} ->
          {:ok, scope}

        {:error, reason} ->
          # A member of an organization that is not `active`: report the
          # organization's state, not `:not_a_member`.
          refuse(user.id, tenant_id, reason)
      end
    end
  end

  def bind(%User{} = user, nil), do: refuse(user.id, nil, :not_bound)
  def bind(_user, tenant_id), do: refuse(nil, tenant_id, :not_a_member)

  @doc """
  May this user bind to this organization at all?

  `bind/2` without building the scope, for callers that only need the decision,
  such as the request pipeline guarding `/workspace/*`. Emits the same refusal
  event.

  Organization state (for example `:tenant_suspended`) is not checked here;
  that refusal belongs to `Lagrange.Scope`.
  """
  @spec verify(User.t() | nil, Ash.UUID.t() | nil) :: :ok | {:error, refusal()}
  def verify(%User{} = user, tenant_id) when is_binary(tenant_id) do
    case Accounts.membership_for(user.id, tenant_id, actor: user) do
      {:ok, %Membership{} = membership} -> admitted(user, membership)
      _none -> refuse(user.id, tenant_id, :not_a_member)
    end
  end

  def verify(%User{} = user, nil), do: refuse(user.id, nil, :not_bound)
  def verify(_user, tenant_id), do: refuse(nil, tenant_id, :not_a_member)

  @doc """
  `verify/2` and `organizations/1` from one memberships read: the user's
  organizations when the user is a member of `tenant_id`, or the same refusal
  `verify/2` gives.
  """
  @spec verify_organizations(User.t() | nil, Ash.UUID.t() | nil) ::
          {:ok, [organization()]} | {:error, refusal()}
  def verify_organizations(%User{} = user, tenant_id) when is_binary(tenant_id) do
    memberships = memberships(user)

    case Enum.find(memberships, &(&1.tenant_id == tenant_id)) do
      nil -> refuse(user.id, tenant_id, :not_a_member)
      membership -> with :ok <- admitted(user, membership), do: {:ok, name(memberships)}
    end
  end

  def verify_organizations(user, tenant_id) do
    with :ok <- verify(user, tenant_id), do: {:ok, []}
  end

  @doc """
  The message the product's authority refused `user`'s binding to
  `tenant_id` with (`accounts/FR-060`), or `nil` when it gave none or no
  longer refuses. Asks `admit/2` again, so the refusal reasons stay atoms.
  """
  @spec refusal_message(User.t(), Ash.UUID.t()) :: String.t() | nil
  def refusal_message(%User{} = user, tenant_id) when is_binary(tenant_id) do
    case Authority.admit(user, tenant_id) do
      {:refuse, message} -> message
      _admitted -> nil
    end
  end

  @doc """
  Rebuilds a session's binding from the session map.

  Called at mount and on every reconnect, so a membership withdrawn while a
  socket was disconnected cannot be resumed from a scope held in memory.
  """
  @spec from_session(map(), User.t() | nil) :: {:ok, Scope.t()} | {:error, refusal()}
  def from_session(session, user) when is_map(session) do
    # The session key is `Lagrange.Scope`'s fact; a second copy here would drift
    # silently into refusing every session.
    bind(user, Scope.tenant_id_from_session(session))
  end

  @doc """
  The organization a user should be bound to when the session names none.

  Exactly one membership binds without asking. None is an explicit outcome.
  Several is a choice the person has to make.
  """
  @spec resolve_default(User.t() | nil) :: {:ok, Ash.UUID.t()} | {:error, refusal()}
  def resolve_default(user) do
    case memberships(user) do
      [] -> {:error, :no_memberships}
      [membership] -> {:ok, membership.tenant_id}
      _several -> {:error, :organization_not_chosen}
    end
  end

  @doc """
  The organizations a user may bind to, named.

  The membership read is authorized as the user. Names are resolved with
  `authorize?: false`, as in `Lagrange.Tenancy.fetch/1`: the tenant read
  policy needs a scope this list exists to obtain. The membership is the
  authorization; only tenants the user belongs to are looked up.
  """
  @spec organizations(User.t() | nil) :: [organization()]
  def organizations(user), do: user |> memberships() |> name()

  defp name([]), do: []

  defp name(memberships) do
    by_id = tenants_by_id(Enum.map(memberships, & &1.tenant_id))

    for membership <- memberships,
        tenant = Map.get(by_id, membership.tenant_id),
        not is_nil(tenant) do
      %{tenant_id: tenant.id, name: tenant.name, state: tenant.state}
    end
  end

  defp memberships(%User{} = user) do
    case Accounts.memberships_for_user(user.id, actor: user) do
      {:ok, memberships} -> memberships
      {:error, _reason} -> []
    end
  end

  defp memberships(_user), do: []

  defp tenants_by_id([]), do: %{}

  defp tenants_by_id(ids) do
    Tenant
    |> Ash.Query.filter(id in ^ids)
    |> Ash.read(authorize?: false)
    |> case do
      {:ok, tenants} -> Map.new(tenants, &{&1.id, &1})
      {:error, _reason} -> %{}
    end
  end

  # The product's authority, for a member who is not an operator.
  defp admitted(%User{operator_id: operator_id}, _membership) when not is_nil(operator_id),
    do: :ok

  defp admitted(user, %Membership{password_held_at: %DateTime{}, tenant_id: tenant_id}),
    do: refuse(user.id, tenant_id, :password_change_required)

  defp admitted(user, %Membership{tenant_id: tenant_id}) do
    case Authority.admit(user, tenant_id) do
      :admit -> :ok
      :change_password -> refuse(user.id, tenant_id, :password_change_required)
      {:refuse, _message} -> refuse(user.id, tenant_id, :refused_by_product)
    end
  end

  defp refuse(user_id, tenant_id, reason) do
    Telemetry.binding_refused(user_id, tenant_id, reason)
    {:error, reason}
  end
end
