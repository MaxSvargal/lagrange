defmodule Lagrange.Accounts do
  @moduledoc "The accounts domain: users, organizations, memberships, invitations and their tokens (`accounts`)."
  @moduledoc tier: :public
  use Lagrange.Domain,
    ash: [otp_app: :lagrange_kernel],
    boundary: [check: [in: false, out: false]]

  @doc """
  PubSub topic carrying membership changes for one user.

  Keyed by user, not organization: a withdrawal must reach every open session
  of that person, each of which decides whether it is affected.

  Subscribed by the web layer's membership hook; published from inside the
  action by `Lagrange.Accounts.Membership.Changes.BroadcastMembershipChange`.
  """
  @spec topic(Ash.UUID.t()) :: String.t()
  def topic(user_id), do: "membership:" <> to_string(user_id)

  @doc """
  PubSub topic every open studio LiveView of one user subscribes to.
  `:lock_sign_in` sends `:disconnect` on it after commit, and
  the web layer sends the view to sign-in.
  """
  @spec socket_topic(Ash.UUID.t()) :: String.t()
  def socket_topic(user_id), do: "user_socket:" <> to_string(user_id)

  @doc "The organization and inviter an invitation names (`accounts/FR-023`)."
  @spec invitation_summary(Lagrange.Accounts.Invitation.t()) ::
          Lagrange.Accounts.Invitation.Summary.t()
  defdelegate invitation_summary(invitation),
    to: Lagrange.Accounts.Invitation.Summary,
    as: :describe

  @doc "The kinds of guide `user` has switched off (`accounts/FR-037`)."
  @spec muted_guidance(Lagrange.Accounts.User.t()) :: MapSet.t(atom())
  def muted_guidance(user) do
    [actor: user, query: [filter: [muted: true], select: [:kind]]]
    |> guidance_preferences!()
    |> MapSet.new(& &1.kind)
  end

  @doc """
  Issues a `:register` challenge for `user` and the creation options the
  studio's browser is handed, as `%{"challengeId", "publicKey"}`. `exclude`
  holds the credential ids the user already has.
  """
  @spec passkey_registration(Lagrange.Accounts.User.t(), [binary()]) ::
          {:ok, map()} | {:error, term()}
  def passkey_registration(%Lagrange.Accounts.User{} = user, exclude \\ []) do
    with {:ok, rp} <- Lagrange.Passkeys.relying_party(:studio),
         {:ok, challenge} <-
           Lagrange.Passkeys.Challenges.issue(
             Lagrange.Accounts.PasskeyChallenge,
             :register,
             {:user_id, user.id}
           ) do
      {:ok,
       %{
         "challengeId" => challenge.id,
         "publicKey" =>
           Lagrange.Passkeys.options(:register,
             relying_party: rp,
             challenge: challenge.challenge,
             user: %{id: user.id, name: user.email},
             exclude: exclude
           )
       }}
    end
  end

  @doc """
  Issues an API token named `name` with grants `scopes` for the scope's
  tenant (`accounts/FR-038`). `expires_at:` among `opts` sets its expiry;
  the secret is in the result's `__metadata__.secret`.
  """
  @spec issue_api_token(String.t(), [String.t()], keyword()) ::
          {:ok, Lagrange.Accounts.ApiToken.t()} | {:error, term()}
  def issue_api_token(name, scopes, opts \\ []) do
    {params, opts} = Keyword.split(opts, [:expires_at])
    mint_api_token(name, scopes, Map.new(params), opts)
  end

  @doc "See `issue_api_token/3`; raises on an error."
  @spec issue_api_token!(String.t(), [String.t()], keyword()) :: Lagrange.Accounts.ApiToken.t()
  def issue_api_token!(name, scopes, opts \\ []) do
    {params, opts} = Keyword.split(opts, [:expires_at])
    mint_api_token!(name, scopes, Map.new(params), opts)
  end

  resources do
    resource(Lagrange.Accounts.Token)

    resource Lagrange.Accounts.User do
      # Read by `Lagrange.Accounts.LocalIdentity` only.
      define(:get_user_by_email, action: :get_by_email, args: [:email])

      # The only member-reachable read of this resource; every other one is
      # authorized to the account itself, auth strategies and operators.
      define(:organization_members, action: :for_shared_organization, args: [:tenant_id])

      define(:change_locale, action: :change_locale, args: [:locale])
      define(:decline_passkey_offer, action: :decline_passkey_offer)

      # Operator-only, each with a reason.
      define(:lock_sign_in, action: :lock_sign_in, args: [:reason])
      define(:unlock_sign_in, action: :unlock_sign_in, args: [:reason])

      # Called by `Lagrange.Operators` with `authorize?: false`; no member
      # reaches them.
      define(:provision_operator_account,
        action: :provision_for_operator,
        args: [:operator_id, :house_tenant_id]
      )

      define(:operator_account, action: :for_operator, args: [:operator_id])
      define(:end_operator_sessions, action: :end_operator_sessions)
    end

    resource Lagrange.Accounts.Membership do
      define(:grant_membership, action: :grant, args: [:user_id, :tenant_id])
      define(:withdraw_membership, action: :withdraw)
      define(:memberships_for_user, action: :for_user, args: [:user_id])
      # Read by `Lagrange.Accounts.TenantLifecycle`.
      define(:memberships_in, action: :for_tenant, args: [:tenant_id])
      define(:membership_for, action: :for_user_in_tenant, args: [:user_id, :tenant_id])

      # The authorized, member-facing roster the studio reaches; unlike
      # `memberships_in`, the platform's unauthorized offboarding read.
      define(:organization_roster, action: :roster_for_tenant, args: [:tenant_id])
    end

    resource Lagrange.Accounts.Invitation do
      define(:invite, action: :invite, args: [:email, :tenant_id])
      define(:accept_invitation, action: :accept)
      define(:resend_invitation, action: :resend)
      define(:get_invitation, action: :read, get_by: [:id])
      define(:pending_invitations_for, action: :pending_for_email, args: [:email])
      define(:outstanding_invitations_in, action: :pending_for_tenant, args: [:tenant_id])
    end

    # The member-facing four are authorized as the member;
    # the last three are the sweeps' and `DomainJoining`'s, called with
    # `authorize?: false`, and refuse any actor.
    resource Lagrange.Accounts.EmailDomainClaim do
      define(:claim_email_domain, action: :claim, args: [:tenant_id, :domain])
      define(:email_domain_claims_in, action: :for_tenant, args: [:tenant_id])
      define(:set_domain_joining, action: :set_joining, args: [:enabled])
      define(:release_email_domain_claim, action: :release)
      define(:mark_email_domain_verified, action: :mark_verified)
      define(:unverified_email_domain_claims, action: :unverified_before, args: [:cutoff])
      define(:joinable_email_domain_claims, action: :joinable_for_domain, args: [:domain])
    end

    # Never member-reachable.
    resource(Lagrange.Accounts.PasskeyChallenge)

    resource Lagrange.Accounts.Passkey do
      define(:register_passkey, action: :register, args: [:challenge_id, :response])
      define(:my_passkeys, action: :mine)
      define(:rename_passkey, action: :rename, args: [:name])
      define(:remove_passkey, action: :remove)
    end

    resource Lagrange.Accounts.JoinExclusion do
      define(:record_join_exclusion, action: :record, args: [:user_id, :tenant_id])
      define(:join_exclusion_for, action: :for_user_in_tenant, args: [:user_id, :tenant_id])
      define(:clear_join_exclusion, action: :clear)
    end

    resource Lagrange.Accounts.Event do
      # The only member-reachable read of the log; `:read` is operators-only.
      define(:events_in, action: :for_tenant, args: [:tenant_id])
    end

    resource Lagrange.Accounts.GuidancePreference do
      define(:set_guidance, action: :set)
      define(:guidance_preferences, action: :for_actor)
    end

    resource Lagrange.Accounts.ApiToken do
      define(:mint_api_token, action: :issue, args: [:name, :scopes])
      define(:list_api_tokens, action: :mine)
      define(:get_api_token, action: :read, get_by: [:id])
      define(:revoke_api_token, action: :revoke)
      define(:authenticate_api_token, action: :authenticate, args: [:secret])
    end

    # The member-facing two are authorized as the member, in the scope's
    # organization; `Lagrange.Accounts.BoundSessions` writes the rest with
    # `authorize?: false`.
    resource Lagrange.Accounts.BoundSession do
      define(:bound_sessions, action: :live)
      define(:end_bound_session, action: :end_session, get_by: [:id])
    end

    resource Lagrange.Accounts.ApiIdempotencyKey do
      define(:claim_idempotency_key, action: :claim, args: [:token_id, :key, :fingerprint])
      define(:idempotency_key, action: :by_key, args: [:token_id, :key])
      define(:settle_idempotency_key, action: :settle, args: [:status, :body])
      define(:release_idempotency_key, action: :release)
    end

    resource Lagrange.Accounts.MessengerLink do
      define(:offer_messenger_link, action: :offer, args: [:channel])
      define(:my_messenger_links, action: :mine)
      define(:link_messenger, action: :link, args: [:token, :address])
      define(:disable_messenger_link, action: :disable, args: [:reason])

      # Read with `authorize?: false` by the bot's handler and the channel
      # port: neither has an actor.
      define(:messenger_link_by_token, action: :by_token, args: [:channel, :token_hash])
      define(:messenger_links_at, action: :at_address, args: [:channel, :address])
      define(:messenger_links_enabled_for, action: :enabled_for, args: [:user_id])
    end

    resource Lagrange.Accounts.NotificationPreference do
      define(:set_notification_preference, action: :set)
      define(:notification_preferences_in, action: :for_actor, args: [:tenant_id])
      define(:my_notification_answers_on, action: :on_channel, args: [:channel])

      # Called by `Lagrange.Accounts.Notification` with `authorize?: false`: a
      # worker has no actor, and the question is whom the platform promised to
      # tell.
      define(:notification_recipients_for,
        action: :enabled_for,
        args: [:tenant_id, :subject, :subject_ref]
      )

      define(:notification_answers_of,
        action: :held_by,
        args: [:user_id, :tenant_id, :subject, :subject_ref]
      )

      define(:notification_email_declined_for,
        action: :declined_email_for,
        args: [:tenant_id, :subject, :subject_ref]
      )
    end
  end

  @doc "The Oban crontab of this context's sweeps."
  @spec crontab() :: [{String.t(), module()}]
  def crontab do
    [
      {"*/15 * * * *", Lagrange.Accounts.Workers.PasskeyChallengeExpiryWorker},
      {"0 * * * *", Lagrange.Accounts.Workers.ExpiredRegistrationWorker}
    ]
  end
end
