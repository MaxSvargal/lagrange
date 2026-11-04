defmodule Lagrange.Accounts.OrganizationCreation do
  @moduledoc """
  An account creates an organization and becomes its member.
  `Lagrange.Accounts.Invitation` is the other way in.

  `Lagrange.Tenancy.Tenant`'s `:provision` is not transactional, so "never a
  memberless organization" is enforced by order:

      provision (state: :provisioning)  ->  grant membership  ->  activate

  An organization is reachable only at `:active`, reached only after the grant
  commits. Activating before granting would leave a memberless organization
  whenever the grant fails.

  The name is resolved first, then `Lagrange.Tenancy.FoundingBound` is asked on
  every path that inserts a row, so an account at the bound can still
  re-submit its own name or reclaim its own stranded row
  (`Lagrange.Tenancy.Stranded`). A reclaim is `count + 1`, so `reclaim/2` asks
  the bound before destroying anything. Names follow `Lagrange.Tenancy.TenantName`.

  A name is unique per founder (`tenancy/FR-013`), so every lookup by name is
  scoped to the submitting account. Its same-name submissions contend on the
  `unique_name` index; the loser reads the winner's row and continues into it,
  and the grant upserts. An existing row is entered only by a member or its
  creator (`created_by_id`); otherwise anyone could join an organization by
  guessing its name.

  The grant goes through `Lagrange.Accounts.grant_membership/3`, so it gets every
  grant's audit row and broadcast. Each terminal outcome emits one
  `[..., :organization, :created | :existing | :refused | :failed]` event, from
  `Lagrange.Accounts.OrganizationCreation.Outcome` only; `:created` counts
  organizations, not attempts.

  Both calls use `authorize?: false`: neither `Lagrange.Tenancy.Tenant` nor
  `Lagrange.Accounts.Membership` authorises the acting account. The `tenant_id`
  comes from the row just created or read, and the grant is to the actor.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.OrganizationCreation.Outcome
  alias Lagrange.Accounts.OrganizationCreation.Refused
  alias Lagrange.Accounts.User
  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.FoundingBound
  alias Lagrange.Tenancy.Stranded
  alias Lagrange.Tenancy.Tenant
  alias Lagrange.Tenancy.TenantName

  @typedoc """
  A created or re-entered organization, and the caller's membership of it.

  `founded?` is `false` for an idempotent re-submission, which succeeds but
  founds nothing.
  """
  @type result :: %{
          tenant: Tenant.t(),
          membership: Ash.Resource.Record.t(),
          founded?: boolean()
        }

  @doc """
  How many organizations one account may found, from
  `Lagrange.Tenancy.FoundingBound`. Read by the HTML form and its error message.
  """
  @spec organizations_per_account() :: pos_integer()
  def organizations_per_account, do: FoundingBound.max()

  @doc """
  The longest organization name this system will store, from
  `Lagrange.Tenancy.TenantName.max_length/0`. Read by the HTML form.
  """
  @spec name_max_length() :: pos_integer()
  def name_max_length, do: TenantName.max_length()

  @doc """
  Creates an organization owned by `user`, or refuses.

  Returns `{:ok, %{tenant: tenant, membership: membership, founded?: founded?}}`
  with the tenant `:active` and the membership committed; no intermediate state
  is reachable.

  Idempotent for the same account and name: a second call returns the first
  call's organization with `founded?: false`.

  Raises, exits and timeouts pass through unchanged, emitting
  `[..., :organization, :failed]` on the way; as error tuples they would be
  indistinguishable from refusals.
  """
  @spec create(User.t() | nil, String.t() | nil) :: {:ok, result()} | {:error, term()}
  def create(user, name) do
    # The only exit. Everything below returns an outcome; nothing below emits.
    Outcome.settle(
      identify(user),
      fn -> wreckage_named(user, name) end,
      fn -> creating(user, name) end
    )
  end

  defp identify(%User{id: id}), do: id
  defp identify(_user), do: nil

  defp creating(%User{} = user, name) do
    with {:ok, name} <- validate_name(name) do
      create_named(user, name)
    end
  end

  defp creating(_user, _name), do: {:refused, :not_authenticated, nil}

  # What a crashed attempt may have left holding this name, for the `:failed`
  # event `Outcome` emits. Looked up by the normalized name, as stored.
  defp wreckage_named(%User{} = user, name) do
    case TenantName.validate(name) do
      {:ok, accepted} -> tenant_named(user, accepted)
      {:error, _reason} -> nil
    end
  end

  defp wreckage_named(_user, _name), do: nil

  @doc """
  The `t:Lagrange.Accounts.OrganizationCreation.Refused.reason/0` inside an error
  returned by `create/2`, or `nil` when the error is something else.

  Callers match on this rather than on a message. `nil` means the failure was
  not a refusal.
  """
  @spec refusal(term()) :: Refused.reason() | nil
  def refusal(%Refused{reason: reason}), do: reason
  def refusal(%{errors: errors}) when is_list(errors), do: Enum.find_value(errors, &refusal/1)
  def refusal(_other), do: nil

  # ---------------------------------------------------------------------------
  # What a name may be
  # ---------------------------------------------------------------------------

  # The rule is `Lagrange.Tenancy.TenantName`'s; never copy it here.
  defp validate_name(name) do
    case TenantName.validate(name) do
      {:ok, accepted} -> {:ok, accepted}
      {:error, reason} -> {:refused, reason, echoable(name, reason)}
    end
  end

  # Echo the refused name back only when that helps: never an over-long name
  # or one that is not valid UTF-8.
  defp echoable(name, :name_required) when is_binary(name), do: name
  defp echoable(_name, _reason), do: nil

  # ---------------------------------------------------------------------------
  # How many
  # ---------------------------------------------------------------------------

  # Asked wherever a row is about to appear: "is there room for one more",
  # since a reclaim turns a zero-slot row into a one-slot row.
  defp room_for_one(user) do
    case FoundingBound.room_for_one?(user.id) do
      :ok ->
        :ok

      # `FoundingBound` answers in two elements, `Outcome` settles three.
      {:refused, :organization_limit_reached} ->
        {:refused, :organization_limit_reached, nil}

      # Fails closed. `:failed`, not a refusal, because the caller cannot fix
      # it; the controller turns it into a 500.
      {:error, error} ->
        fail(:bound_check_failed, error, nil)
    end
  end

  # ---------------------------------------------------------------------------

  # Resolve the name first, then decide. See the moduledoc.
  defp create_named(user, name) do
    case tenant_named(user, name) do
      nil -> provision(user, name)
      tenant -> observe(user, tenant)
    end
  end

  # The only call to `Lagrange.Tenancy.provision_tenant/3`; the bound comes first.
  defp provision(user, name) do
    with :ok <- room_for_one(user) do
      insert(user, name)
    end
  end

  # `Ash.Error.Invalid` is a lost unique-name arbitration; anything else is
  # `:failed`, never sent to `observe/2`, which would call the row this call
  # just stranded "being prepared". `provision_tenant/3` is one `INSERT`;
  # commit-then-die is `adopt/3`'s case.
  defp insert(user, name) do
    case Tenancy.provision_tenant(name, %{created_by_id: user.id}, authorize?: false) do
      {:ok, tenant} ->
        adopt(user, tenant, true)

      {:error, %Ash.Error.Invalid{} = error} ->
        arbitrated(user, name, error)

      {:error, error} ->
        fail(:provision_failed, error, own_wreckage(user, name))
    end
  end

  # Lost the unique index, or a validation refused. Re-read rather than
  # inspecting the error's shape: is there a row holding this name now?
  defp arbitrated(user, name, error) do
    case tenant_named(user, name) do
      nil -> fail(:provision_failed, error, nil)
      tenant -> observe(user, tenant)
    end
  end

  # The wreckage, only when it is this caller's: naming another account's row
  # would leak its identifiers into this failure event.
  defp own_wreckage(user, name) do
    case tenant_named(user, name) do
      %Tenant{} = tenant -> if owns?(user, tenant), do: tenant
      nil -> nil
    end
  end

  # ---------------------------------------------------------------------------
  # What counts as a provision that did not finish
  # ---------------------------------------------------------------------------
  #
  # The rule is `Lagrange.Tenancy.Stranded`'s; a local copy could disagree with it
  # and open an unbounded creation path.

  # A name already in use; telling its cases apart is this module's security.
  # Ownership is checked before wreckage, or an account that only typed a name
  # could reach `reclaim/2` and drop another account's schema.
  defp observe(user, tenant) do
    cond do
      # Committed double submit: the grant exists, so this call founds nothing.
      member?(user, tenant.id) ->
        adopt(user, tenant, false)

      # Somebody else's organization, or one without `created_by_id`. A stranded
      # row answers `:name_recovering`: the name returns once
      # `Lagrange.Tenancy.Workers.TenancyReconciler` discards it. Nothing else is
      # disclosed.
      not owns?(user, tenant) ->
        {:refused, taken_reason(tenant), tenant.name}

      # The account that stranded the row may reclaim the name immediately.
      Stranded.stranded?(tenant) ->
        reclaim(user, tenant)

      # Their own, still `:provisioning`, not wreckage: refused. No inspection
      # separates a complete schema from a half-migrated one. (The `member?`
      # branch adopts one, because a membership proves the provision returned.)
      tenant.state == :provisioning ->
        {:refused, :organization_provisioning, tenant.name}

      # Their own and finished, but the grant never landed: finishing it is the
      # repair.
      true ->
        adopt(user, tenant, false)
    end
  end

  defp owns?(_user, %Tenant{created_by_id: nil}), do: false
  defp owns?(%User{id: id}, %Tenant{created_by_id: created_by_id}), do: created_by_id == id

  defp taken_reason(tenant) do
    if Stranded.stranded?(tenant), do: :name_recovering, else: :name_taken
  end

  # Grant, then activate; never the other way round. Refuse before either, so
  # a refusal leaves no membership of an organization being torn down.
  defp adopt(user, tenant, founded?) do
    with :ok <- adoptable(tenant),
         {:ok, membership} <- grant(user, tenant),
         {:ok, tenant} <- activate(tenant) do
      {:ok, %{tenant: tenant, membership: membership, founded?: founded?}}
    else
      {:refused, _reason, _name} = refused ->
        refused

      {:error, error} ->
        # The row and schema exist, so the operator needs the tenant named.
        fail(:adoption_failed, error, tenant)
    end
  end

  # The states `activate/1` can finish from. Anything else is an organization
  # on its way out, refused before the grant.
  defp adoptable(%Tenant{state: state}) when state in [:provisioning, :active], do: :ok
  defp adoptable(%Tenant{} = tenant), do: offboarding_refusal(tenant)

  defp offboarding_refusal(%Tenant{state: state, name: name}),
    do: {:refused, :"tenant_#{state}", name}

  # Remove the row holding the name, then create what the caller asked for.
  # The bound is asked before anything is destroyed. Only the row's own
  # account reaches here (`observe/2`).
  defp reclaim(user, tenant) do
    with :ok <- room_for_one(user) do
      discard_and_replace(user, tenant)
    end
  end

  defp discard_and_replace(user, tenant) do
    # `:ok`, not `{:ok, record}` -- a destroy code interface returns the former.
    case Tenancy.discard_stranded_tenant(tenant, actor: user, authorize?: false) do
      :ok ->
        provision(user, tenant.name)

      {:error, error} ->
        # Somebody else reclaimed it first, or it stopped being stranded
        # (`Lagrange.Tenancy.Validations.IsStranded` refused). Re-read and decide
        # again.
        case tenant_named(user, tenant.name) do
          nil ->
            provision(user, tenant.name)

          %Tenant{id: same} when same == tenant.id ->
            fail(:reclaim_failed, error, tenant)

          other ->
            observe(user, other)
        end
    end
  end

  # `:grant` upserts, yet concurrent callers can still hit the unique index.
  # On error, re-read: if the grant exists, the callers agreed.
  defp grant(user, tenant) do
    case Accounts.grant_membership(user.id, tenant.id,
           actor: user,
           authorize?: false,
           context: %{granted_via: :creation}
         ) do
      {:ok, membership} ->
        {:ok, membership}

      {:error, error} ->
        case Accounts.membership_for(user.id, tenant.id, authorize?: false) do
          {:ok, %{} = membership} -> {:ok, membership}
          _absent -> {:error, error}
        end
    end
  end

  # Same shape: two callers activating one tenant agree. Re-read the row
  # before reporting a failure.
  defp activate(%Tenant{state: :provisioning} = tenant) do
    case Tenancy.activate_tenant(tenant, authorize?: false) do
      {:ok, activated} ->
        {:ok, activated}

      {:error, error} ->
        case Tenancy.get_tenant(tenant.id, authorize?: false) do
          {:ok, %Tenant{state: :active} = active} -> {:ok, active}
          _otherwise -> {:error, error}
        end
    end
  end

  defp activate(%Tenant{state: :active} = tenant), do: {:ok, tenant}

  # No clause for `:suspended` or `:offboarding`: `adoptable/1` refuses them
  # before the grant.

  defp member?(user, tenant_id) do
    case Accounts.membership_for(user.id, tenant_id, authorize?: false) do
      {:ok, nil} -> false
      {:ok, _membership} -> true
      {:error, _reason} -> false
    end
  end

  # `authorize?: false`, as in `Lagrange.Accounts.Binding.organizations/1`: the
  # caller holds no scope for the tenant yet.
  defp tenant_named(%User{id: founder}, name) do
    Tenant
    |> Ash.Query.filter(created_by_id == ^founder and name == ^name)
    |> Ash.Query.limit(1)
    |> Ash.read(authorize?: false)
    |> case do
      {:ok, [tenant]} -> tenant
      _other -> nil
    end
  end

  # A term, not an emission: `Outcome` settles it.
  defp fail(stage, error, tenant), do: {:failed, stage, error, tenant}
end
