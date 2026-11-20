defmodule Lagrange.Accounts.Invitation do
  @moduledoc """
  A grant-in-waiting: one email address, one organization, one use.

  Addressed to an `email`, not a `user_id`: the invitee usually has no account
  yet, and a shell account would be a second account. On acceptance the account
  is the actor and must hold the invited address.

  `tenant_id` is a plain attribute, with no `multitenancy` block (an invitation
  must be readable without a scope) and no `belongs_to` to
  `Lagrange.Tenancy.Tenant`.

  Acceptance refuses with `Lagrange.Accounts.Invitation.Refused`;
  `Lagrange.Accounts.Invitation.Validations.Acceptable` orders the reasons:
  `:already_accepted` (decided by PostgreSQL, see
  `Lagrange.Accounts.Invitation.Changes.ArbitrateSingleUse`), `:superseded`,
  `:expired`, then the organization's state. Acceptance never reads
  `invited_by_id`, so an invitation outlives its issuer's membership.

  ## Who may do what

  * **read** — the invited address, or the member who issued it; holding the
    link is not enough, so the id is safe as the link's secret.
  * **invite** — any member of the organization.
  * **accept** — only the account holding the invited address; anyone else
    sees the invitation as absent.

  There is no `:destroy` and no general `:update`, which could move
  `tenant_id` or clear `accepted_at`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [
      AshEvents.Events,
      Lagrange.Resource.OperatorAccess,
      Lagrange.Resource,
      Lagrange.Resource.Effects
    ]

  alias Lagrange.Accounts.Invitation.Refused

  @default_validity_days 7

  postgres do
    table("invitations")

    custom_indexes do
      index([:tenant_id, :id], name: "invitations_tenant_id_id_index", concurrently: true)
      index([:invited_by_id], name: "invitations_invited_by_id_index")
    end
  end

  policies do
    # The platform-admin bypass is prepended by `Lagrange.Resource.OperatorAccess`.
    #
    # Scoped to this one action: it admits a member to their organization's
    # outstanding invitations only; anyone else falls through to the policy below.
    bypass action(:pending_for_tenant) do
      authorize_if(
        {Lagrange.Accounts.Checks.ProductAllows,
         member: Lagrange.Accounts.Checks.ActorIsOrganizationMember}
      )
    end

    policy action_type(:read) do
      # `email` is not nullable, so with no actor `^actor(:email)` is `nil`,
      # this compiles to `email IS NULL`, and the read filters to no rows.
      authorize_if(expr(email == ^actor(:email)))

      # `invited_by_id` is nullable, so without the `not is_nil` guard an
      # actorless read matches every platform-issued invitation.
      authorize_if(expr(not is_nil(invited_by_id) and invited_by_id == ^actor(:id)))
    end

    policy action(:invite) do
      authorize_if(
        {Lagrange.Accounts.Checks.ProductAllows,
         member: Lagrange.Accounts.Checks.ActorIsOrganizationMember}
      )
    end

    policy action(:accept) do
      authorize_if(expr(email == ^actor(:email)))
    end
  end

  # Issuing and accepting each write a row in `Lagrange.Accounts.Event`. For
  # `:accept` see also `Lagrange.Accounts.Invitation.Changes.RecordAuditSubject`.
  events do
    event_log(Lagrange.Accounts.Event)
  end

  tenant_isolation do
    isolated?(:by_check)

    reason(
      "the organization's view (:pending_for_tenant, :invite) is " <>
        "admitted by Lagrange.Accounts.Checks.ActorIsOrganizationMember; " <>
        "every other read is the invited address's or the inviter's"
    )
  end

  tenant_content do
    key(:tenant_id)
  end

  observability do
    funnel(:collaboration, step: :invited, on: :invite)
  end

  # In the action, not in the caller: an invitation nobody was told about is
  # not an invitation.
  effects do
    effect(:send_invitation,
      on: [:invite, :reissue],
      run: Lagrange.Accounts.Invitation.Effects.SendInvitation,
      retry: 5
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    # `:ci_string` to match `Lagrange.Accounts.User.email`; the acceptance policy
    # compares the two columns directly.
    attribute :email, :ci_string do
      allow_nil?(false)
      public?(true)
    end

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # Not nullable: an invitation with no expiry is a standing grant.
    attribute :expires_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&__MODULE__.default_expiry/0)
    end

    # Single use: `NULL` means unused; `Changes.ArbitrateSingleUse` makes the
    # database decide the transition away from it.
    attribute :accepted_at, :utc_datetime_usec do
      public?(true)
    end

    # Set by `:resend` on the row it replaces; the id is the link, so the
    # newer row is the newer link.
    attribute :superseded_by_id, :uuid do
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  relationships do
    # Null means "issued by the platform": the first invitation into a new
    # organization has no member to attribute. See `Changes.AttributeIssueToActor`.
    belongs_to :invited_by, Lagrange.Accounts.User do
      allow_nil?(true)
      public?(true)
    end
  end

  actions do
    # Written out rather than `defaults([:read])` to carry a description; the
    # pagination block must stay or it silently stops paginating.
    read :read do
      primary?(true)

      description("""
      Invitations the actor may see: the ones addressed to their email address,
      and the ones they issued themselves. An organization's pending list is
      `:pending_for_tenant`.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :pending_for_email do
      description("Unaccepted, unexpired invitations addressed to one address.")

      argument :email, :ci_string do
        allow_nil?(false)
      end

      filter(expr(email == ^arg(:email) and is_nil(accepted_at) and expires_at > now()))
      prepare(build(sort: [inserted_at: :asc]))
    end

    # The organization's outstanding invitations, whoever issued them. Kept
    # apart from `pending_for_email` so the acceptance path's read stays
    # narrowly authorized. "Outstanding" means the same in both.
    read :pending_for_tenant do
      description("Unaccepted, unexpired invitations issued for one organization.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and is_nil(accepted_at) and expires_at > now()))
      prepare(build(sort: [inserted_at: :asc]))
    end

    create :invite do
      description("Invites an email address to one organization (FR-012).")
      accept([:email, :tenant_id, :expires_at])

      change(Lagrange.Accounts.Invitation.Changes.AttributeIssueToActor)
      change(Lagrange.Accounts.Invitation.Changes.RecordAuditSubject)

      # Nobody is invited into the house tenant.
      validate(Lagrange.Accounts.Validations.HouseAdmitsOperatorAccounts)
    end

    create :reissue do
      description("""
      The replacement row a resend creates (`accounts/FR-023`). Called only by
      `Changes.Supersede`, inside the resend's transaction; issued by the
      platform, so no member is recorded, and mailed by its `:send_invitation` effect.
      """)

      accept([:email, :tenant_id])
      change(Lagrange.Accounts.Invitation.Changes.RecordAuditSubject)
    end

    update :resend do
      description("""
      Replaces a pending invitation's link (`accounts/FR-023`): a new
      invitation for the same address and organization with a fresh expiry,
      this one expired now and pointed at it, and the new one mailed by its
      effect. Refused unless pending. An operator's act, with a reason, audited.
      """)

      accept([])
      require_atomic?(false)

      validate(Lagrange.Accounts.Invitation.Validations.Resendable)
      change(Lagrange.Accounts.Invitation.Changes.Supersede)
      change(Lagrange.Accounts.Invitation.Changes.RecordAuditSubject)
    end

    update :accept do
      description("Accepts an invitation, granting the actor membership (FR-013, FR-014).")

      # Acceptance touches other tables, so it cannot be atomic; the race rests
      # on the UPDATE statement (`Changes.ArbitrateSingleUse`).
      require_atomic?(false)

      # The message. Three distinguishable reasons, first match wins.
      validate(Lagrange.Accounts.Invitation.Validations.Acceptable)

      # The arbiter. `UPDATE … WHERE accepted_at IS NULL`, plus the after_action
      # grant that only the winner reaches.
      change(Lagrange.Accounts.Invitation.Changes.ArbitrateSingleUse)
      change(set_attribute(:accepted_at, &DateTime.utc_now/0))
      change(Lagrange.Accounts.Invitation.Changes.RecordAuditSubject)
      change(Lagrange.Accounts.Invitation.Changes.GrantMembership)
    end
  end

  @doc """
  The default expiry for a new invitation: #{@default_validity_days} days.
  """
  @spec default_expiry() :: DateTime.t()
  def default_expiry do
    DateTime.add(DateTime.utc_now(), @default_validity_days * 24 * 60 * 60, :second)
  end

  @doc """
  Where an invitation stands for the page its link opens (`accounts/FR-023/S1`).
  """
  @spec state(t()) :: :pending | :expired | :superseded | :already_accepted
  def state(%__MODULE__{accepted_at: at}) when not is_nil(at), do: :already_accepted
  def state(%__MODULE__{superseded_by_id: id}) when not is_nil(id), do: :superseded

  def state(%__MODULE__{expires_at: expires_at}) do
    if DateTime.compare(expires_at, DateTime.utc_now()) == :gt, do: :pending, else: :expired
  end

  @doc """
  The `t:Lagrange.Accounts.Invitation.Refused.reason/0` inside an error returned by
  `:accept`, or `nil` when the error is something else.

  Callers match on this rather than on a message.
  """
  @spec refusal(term()) :: Refused.reason() | nil
  def refusal(%Refused{reason: reason}), do: reason
  def refusal(%{errors: errors}) when is_list(errors), do: Enum.find_value(errors, &refusal/1)
  def refusal(_other), do: nil
end
