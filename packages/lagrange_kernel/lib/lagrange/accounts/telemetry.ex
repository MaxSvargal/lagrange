defmodule Lagrange.Accounts.Telemetry do
  @moduledoc """
  What identity emits.

  ## Events

  | Event | When | Metadata |
  |---|---|---|
  | `[:lagrange, :accounts, :session, :started]` | a sign-in succeeded | `user_id`, `activity` |
  | `[:lagrange, :accounts, :session, :refused]` | a sign-in did not succeed | `activity`, `reason` |
  | `[:lagrange, :accounts, :session, :ended]` | a sign-out completed | `user_id` |
  | `[:lagrange, :accounts, :access, :refused]` | a surface refused an unauthenticated request | `surface`, `reason` |
  | `[:lagrange, :accounts, :binding, :established]` | a session bound to an organization | `user_id`, `tenant_id`, `session_id` |
  | `[:lagrange, :accounts, :binding, :seen]` | a request on a bound session was recorded | `user_id`, `tenant_id` |
  | `[:lagrange, :accounts, :binding, :switched]` | a bound session moved to another organization | `user_id`, `from_tenant_id`, `tenant_id` |
  | `[:lagrange, :accounts, :binding, :refused]` | a binding was refused | `user_id`, `tenant_id`, `reason` |
  | `[:lagrange, :accounts, :binding, :ended]` | a bound session left its organization | `user_id`, `tenant_id`, `reason`, `session_id`, and `ended_by` when a member ended it |
  | `[:lagrange, :accounts, :organization, :created]` | an account **founded** an organization | `user_id`, `tenant_id` |
  | `[:lagrange, :accounts, :organization, :existing]` | a re-submission returned one already founded | `user_id`, `tenant_id` |
  | `[:lagrange, :accounts, :organization, :refused]` | a creation was refused, with a reason | `user_id`, `reason` |
  | `[:lagrange, :accounts, :organization, :failed]` | a creation failed in the infrastructure | `user_id`, `stage` |

  Every refusal is its own event with a bare-atom reason (as in `Lagrange.Scope`),
  so "nobody was refused" is distinguishable from "nobody arrived".

  No email address, password, token, JWT claim or token identifier reaches
  these functions; they take a user id, a reason and, for a binding, the
  bound session's row id as `session_id` (`accounts/FR-072`), `nil` when the
  session holds no token. A switch ends one row and starts another, so each
  organization's journal pairs a start with its end by that id. A refused
  sign-in carries no user attribution, since the only identifier is a typed
  address that may belong to someone else.

  `:binding, :established` fires where the bound session is recorded
  (`Lagrange.Accounts.BoundSessions.bound/5`), not in
  `Lagrange.Accounts.Binding.bind/2`, which reruns on every mount and reconnect;
  binding refusals do fire from `bind/2`.
  """
  @moduledoc tier: :public

  @prefix [:lagrange, :accounts]

  @doc """
  A sign-in succeeded and a session now exists for `user_id`.

  `activity` is `ash_authentication`'s `{strategy, phase}` tuple, so sign-in,
  confirmation and password reset are distinguishable under one event name.
  """
  @spec session_started(term(), term()) :: :ok
  def session_started(user_id, activity) do
    emit([:session, :started], %{user_id: user_id, activity: activity})
  end

  @doc """
  A sign-in attempt did not produce a session.

  `reason` must be an atom naming the class of failure, never the message shown
  to the person and never the credential they supplied.
  """
  @spec session_refused(term(), atom()) :: :ok
  def session_refused(activity, reason) when is_atom(reason) do
    emit([:session, :refused], %{activity: activity, reason: reason})
  end

  @doc "A sign-out completed. `user_id` may be `nil` when the session held none."
  @spec session_ended(term()) :: :ok
  def session_ended(user_id) do
    emit([:session, :ended], %{user_id: user_id})
  end

  @doc """
  A surface refused a request because no authenticated user was on it.

  Distinct from `session_refused/2`: nothing was attempted; somebody reached a
  surface that needs a session while holding none.
  """
  @spec access_refused(term(), atom()) :: :ok
  def access_refused(surface, reason) when is_atom(reason) do
    emit([:access, :refused], %{surface: surface, reason: reason})
  end

  @doc """
  A session bound to an organization.

  Emitted where the bound session is recorded, for a first binding and for
  the organization a switch enters; re-verifying at mount or reconnect, or
  re-binding the organization already bound, emits nothing. `session_id`
  is the bound session's row id, `nil` for a session that holds no token.
  """
  @spec binding_established(term(), term(), term()) :: :ok
  def binding_established(user_id, tenant_id, session_id \\ nil) do
    emit([:binding, :established], %{
      user_id: user_id,
      tenant_id: tenant_id,
      session_id: session_id
    })
  end

  @doc "A request on a bound session was recorded, at most once per interval."
  @spec binding_seen(term(), term()) :: :ok
  def binding_seen(user_id, tenant_id) do
    emit([:binding, :seen], %{user_id: user_id, tenant_id: tenant_id})
  end

  @doc """
  A bound session moved to another organization.

  `tenant_id` is the organization now bound; `from_tenant_id` is the one left.
  """
  @spec organization_switched(term(), term(), term()) :: :ok
  def organization_switched(user_id, from_tenant_id, tenant_id) do
    emit([:binding, :switched], %{
      user_id: user_id,
      from_tenant_id: from_tenant_id,
      tenant_id: tenant_id
    })
  end

  @doc """
  A binding was refused.

  `reason` is one of `Lagrange.Accounts.Binding`'s refusals, as a bare atom.
  `user_id` and `tenant_id` may each be `nil`: a hand-built request can name an
  organization with no session behind it.
  """
  @spec binding_refused(term(), term(), atom()) :: :ok
  def binding_refused(user_id, tenant_id, reason) when is_atom(reason) do
    emit([:binding, :refused], %{user_id: user_id, tenant_id: tenant_id, reason: reason})
  end

  @doc """
  A bound session left its organization (`accounts/FR-063`).

  `reason` is `:sign_out`, `:switch` (the session moved to another
  organization), `:refused_by_product` or `:password_change_required` (the
  product's authority stopped admitting the person), `:idle` (no request
  from the person within the organization's idle limit, `accounts/FR-062`),
  `:ended_by_member` (a member ended it, `accounts/FR-066`; `ended_by`
  names that member), `:password_changed` (the person changed the
  password in another session, `accounts/FR-065`) or `:membership_withdrawn`
  (the person's membership in the organization ended, `accounts/FR-073`;
  the person stays signed in). A product keeps its journal by attaching a
  handler here; `session_id` is the row id its start carried, or `nil`
  (`accounts/FR-072`).
  """
  @type ended_reason ::
          :sign_out
          | :switch
          | :refused_by_product
          | :password_change_required
          | :idle
          | :ended_by_member
          | :password_changed
          | :membership_withdrawn
  @ended_reasons [
    :sign_out,
    :switch,
    :refused_by_product,
    :password_change_required,
    :idle,
    :password_changed,
    :membership_withdrawn
  ]
  @spec binding_ended(term(), term(), ended_reason(), term()) :: :ok
  def binding_ended(user_id, tenant_id, reason, session_id \\ nil)
      when reason in @ended_reasons do
    emit([:binding, :ended], %{
      user_id: user_id,
      tenant_id: tenant_id,
      reason: reason,
      session_id: session_id
    })
  end

  # `:ended_by_member` with the member who ended the session; only
  # `Lagrange.Accounts.BoundSession` ends one so.
  @doc false
  def binding_ended_by(user_id, tenant_id, ended_by, session_id \\ nil) do
    emit([:binding, :ended], %{
      user_id: user_id,
      tenant_id: tenant_id,
      reason: :ended_by_member,
      ended_by: ended_by,
      session_id: session_id
    })
  end

  @doc """
  An account founded an organization and became its member.

  Counts organizations, never attempts: an idempotent re-submission emits
  `organization_existing/2` instead. Emitted once, after both the tenant and
  the membership have committed. The membership itself is reported by
  `Lagrange.Accounts.Membership`'s `:grant`, not here.
  """
  @spec organization_created(term(), term()) :: :ok
  def organization_created(user_id, tenant_id) do
    emit([:organization, :created], %{user_id: user_id, tenant_id: tenant_id})
  end

  @doc """
  A creation was refused.

  `reason` is one of `t:Lagrange.Accounts.OrganizationCreation.Refused.reason/0`,
  as a bare atom. There is no `tenant_id`: a refused creation has no
  organization.
  """
  @spec organization_creation_refused(term(), atom()) :: :ok
  def organization_creation_refused(user_id, reason) when is_atom(reason) do
    emit([:organization, :refused], %{user_id: user_id, reason: reason})
  end

  @doc """
  A re-submission returned an organization the account had already founded.

  Neither a creation nor a refusal; its rate is the double-submission rate.
  """
  @spec organization_existing(term(), term()) :: :ok
  def organization_existing(user_id, tenant_id) do
    emit([:organization, :existing], %{user_id: user_id, tenant_id: tenant_id})
  end

  @doc """
  A creation failed for a reason that is nobody's decision.

  Not a refusal: the provision, grant or activation did not work, and the
  person cannot fix it by editing anything.

  `stage` names where it broke (`:provision_failed`, `:bound_check_failed`,
  `:adoption_failed`, `:reclaim_failed`) as a bare atom, never the underlying
  error, which can carry a changeset.

  `tenant_id` names the row a failure left behind (for example at
  `:adoption_failed`), or is `nil` when there is none. It is the platform's
  UUID, never anything the tenant owns.
  """
  @spec organization_creation_failed(term(), atom(), Lagrange.Tenancy.Tenant.t() | nil) :: :ok
  def organization_creation_failed(user_id, stage, tenant \\ nil) when is_atom(stage) do
    emit([:organization, :failed], %{
      user_id: user_id,
      stage: stage,
      tenant_id: tenant && tenant.id
    })
  end

  @doc """
  Every event identity emits, so observability can attach without duplicating
  the list.
  """
  @spec events() :: [[atom()]]
  def events do
    [
      @prefix ++ [:session, :started],
      @prefix ++ [:session, :refused],
      @prefix ++ [:session, :ended],
      @prefix ++ [:access, :refused],
      @prefix ++ [:binding, :established],
      @prefix ++ [:binding, :seen],
      @prefix ++ [:binding, :switched],
      @prefix ++ [:binding, :refused],
      @prefix ++ [:binding, :ended],
      @prefix ++ [:organization, :created],
      @prefix ++ [:organization, :existing],
      @prefix ++ [:organization, :refused],
      @prefix ++ [:organization, :failed],
      [:lagrange, :passkeys, :counter_regressed],
      [:lagrange, :notification, :readers],
      [:lagrange, :notification, :fallback]
    ]
  end

  defp emit(suffix, metadata) do
    :telemetry.execute(@prefix ++ suffix, %{count: 1}, metadata)
  end
end
