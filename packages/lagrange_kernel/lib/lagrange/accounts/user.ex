defmodule Lagrange.Accounts.User do
  @moduledoc "A person who signs in, with their identity and preferences (`accounts`)."
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [
      AshAuthentication,
      Lagrange.Passkeys.Strategy,
      AshEvents.Events,
      Lagrange.Resource
    ]

  postgres do
    table("users")
  end

  @operator_email_domain "operators.invalid"

  @doc """
  The reserved domain of every operator's studio account. `.invalid` can never
  be delivered to, and registration refuses it.
  """
  @spec operator_email_domain() :: String.t()
  def operator_email_domain, do: @operator_email_domain

  @doc "The address of the studio account of the operator `operator_id`."
  @spec operator_email(Ecto.UUID.t()) :: String.t()
  def operator_email(operator_id), do: "operator-#{operator_id}@#{@operator_email_domain}"

  # Who may read a user. Ash forbids any action no policy authorizes, so these
  # policies grant permission; they are not what closes the resource. The
  # membership clause is the `:for_shared_organization` bypass below.
  policies do
    # AshAuthentication's own reads run with `ash_authentication?` set; without
    # this bypass sign-in cannot read the user it is authenticating.
    bypass(AshAuthentication.Checks.AshAuthenticationInteraction) do
      authorize_if(always())
    end

    # A platform role is granted only by the operator command
    # (`Lagrange.Accounts.PlatformRoles`), not even by an operator's session, so
    # this sits ahead of the operator bypass. Its system actor is a map no
    # request can produce.
    policy action([:grant_platform_role, :revoke_platform_role]) do
      authorize_if(actor_attribute_equals(:platform_role_grant?, true))
    end

    # Platform operators, by the same check `Lagrange.Tenancy.Tenant` uses.
    bypass(actor_attribute_equals(:platform_admin?, true)) do
      authorize_if(always())
    end

    # An enabled operator reads every account, for the admin's user list.
    # Reads only; operator writes are the named actions below.
    bypass action_type(:read) do
      authorize_if(Lagrange.Resource.Checks.ActorIsOperator)
    end

    # Locking and unlocking sign-in are operator acts. Locking needs a second
    # factor confirmed in the last 10 minutes; unlocking harms no one.
    policy action(:lock_sign_in) do
      forbid_unless(Lagrange.Resource.Checks.RecentSecondFactor)
      authorize_if(Lagrange.Resource.Checks.ActorIsOperator)
    end

    policy action(:unlock_sign_in) do
      authorize_if(Lagrange.Resource.Checks.ActorIsOperator)
    end

    # Members of one organization may read each other. Scoped to this action,
    # never `action_type(:read)`, and placed before the read policy. A refused
    # actor falls through to `id == ^actor(:id)` and gets nothing.
    bypass action(:for_shared_organization) do
      authorize_if(
        {Lagrange.Accounts.Checks.ProductAllows,
         member: Lagrange.Accounts.Checks.ActorIsOrganizationMember}
      )
    end

    # A person changes their own language and nobody else's. By action, not
    # type, so it never authorizes future updates keyed on the actor.
    policy action(:change_locale) do
      authorize_if(expr(id == ^actor(:id)))
    end

    policy action(:decline_passkey_offer) do
      authorize_if(expr(id == ^actor(:id)))
    end

    policy action_type(:read) do
      # A signed-in user may read themselves. This is what makes
      # `Lagrange.Scope`'s actor loadable by the surfaces that display it.
      authorize_if(expr(id == ^actor(:id)))
    end

    # No policy for `:create`, `:update` or `:destroy` on purpose: strategy
    # writes pass the first bypass, and Ash refuses every other write. An
    # explicit `forbid_if always()` would forbid ahead of any later policy
    # that allows a write.
  end

  authentication do
    add_ons do
      log_out_everywhere do
        apply_on_password_change? true
      end

      confirmation :confirm_new_user do
        monitor_fields [:email]
        confirm_on_create? true
        confirm_on_update? false
        require_interaction? true
        confirmed_at_field :confirmed_at
        # `:establish_local_identity` is here because a self-contained local
        # deployment has no mailbox; otherwise the first-run create would run
        # the mail sender and could open an SMTP socket.
        auto_confirm_actions [
          :sign_in_with_magic_link,
          :reset_password_with_token,
          :establish_local_identity,
          :provision_for_operator
        ]

        sender Lagrange.Accounts.User.Senders.SendNewUserConfirmationEmail
      end
    end

    tokens do
      enabled? true
      token_resource Lagrange.Accounts.Token
      signing_secret Lagrange.Secrets
      store_all_tokens? true
      require_token_presence_for_authentication? true
    end

    strategies do
      password :password do
        identity_field :email
        hash_provider AshAuthentication.BcryptProvider

        # A password sign-in is refused until the address is confirmed. Reads
        # the confirmation add-on's `confirmed_at_field`, so any
        # `auto_confirm_actions` entry also admits. Gates the password
        # strategy only; the other sign-in paths confirm as they go.
        require_confirmed_with :confirmed_at

        resettable do
          sender Lagrange.Accounts.User.Senders.SendPasswordResetEmail
          # these configurations will be the default in a future release
          password_reset_action_name :reset_password_with_token
          request_password_reset_action_name :request_password_reset_token
        end
      end

      remember_me :remember_me

      passkey :passkey do
        relying_party(:studio)
        passkey_resource(Lagrange.Accounts.Passkey)
        challenge_resource(Lagrange.Accounts.PasskeyChallenge)
      end
    end
  end

  # `log_out_everywhere` on every password write but `:change_password`,
  # which keeps the caller's session (`EndOtherSessions`). Written here, the
  # add-on's transformer adds no second one.
  changes do
    change(
      {AshAuthentication.AddOn.LogOutEverywhere.OnPasswordChange,
       hashed_password_field: :hashed_password},
      on: [:update],
      where: [negate(action_is(:change_password))]
    )
  end

  # Only platform role grants and revocations are audited here; the library's
  # own writes are not identity acts.
  events do
    event_log(Lagrange.Accounts.Event)
    only_actions([:grant_platform_role, :revoke_platform_role])
  end

  tenant_isolation do
    isolated?(:by_check)

    reason(
      "an account belongs to no one tenant: a read is the actor's " <>
        "own account, or accounts sharing an organization through " <>
        "Lagrange.Accounts.Checks.ActorIsOrganizationMember"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :email, :ci_string do
      allow_nil?(false)
      public?(true)
    end

    # Nil only on an operator's studio account, which signs in by the operator
    # handoff alone.
    attribute :hashed_password, :string do
      allow_nil?(true)
      sensitive?(true)
    end

    attribute(:confirmed_at, :utc_datetime_usec)

    # The language this person reads the product in. Written by
    # `:change_locale`, and by registration from the request's language.
    attribute :locale, Lagrange.Accounts.Locale do
      allow_nil?(false)
      default(:en)
      public?(true)
    end

    # `nil` or `:curator`. Read from the stored row by each check, never
    # carried in a session.
    # Written only by `:grant_platform_role`/`:revoke_platform_role`.
    attribute :platform_role, :atom do
      constraints(one_of: [:curator])
      public?(true)
      writable?(false)
    end

    # Set by `:lock_sign_in`, cleared by
    # `:unlock_sign_in`, and read by every way in: a locked account signs in by
    # no strategy and loads from no session.
    attribute :sign_in_locked_at, :utc_datetime_usec do
      public?(true)
      writable?(false)
    end

    # Set by `:decline_passkey_offer`.
    attribute :passkey_offer_declined_at, :utc_datetime_usec do
      public?(true)
      writable?(false)
    end

    # The operator's reason, for the admin. Never shown to the person.
    attribute :sign_in_locked_reason, :string do
      public?(true)
      writable?(false)
    end

    # The operator whose studio account this is. Nil on
    # every customer. Written only by `:provision_for_operator`.
    attribute :operator_id, :uuid do
      public?(true)
      writable?(false)
    end
  end

  # `memberships` is read-only, a named path for `exists/2` in
  # `:for_shared_organization`; writes go through `Lagrange.Accounts.Membership`.
  relationships do
    has_many :memberships, Lagrange.Accounts.Membership do
      destination_attribute(:user_id)
      public?(false)
    end

    # For the admin's "last signed in". Every session is a stored token whose
    # subject names the user; an ended one has purpose "revocation". No
    # foreign key: the subject is a string.
    has_many :passkeys, Lagrange.Accounts.Passkey do
      public?(false)
    end

    has_many :session_tokens, Lagrange.Accounts.Token do
      no_attributes?(true)
      public?(false)

      filter(
        expr(
          subject == "user?id=" <> type(parent(id), :string) and
            purpose in ["user", "revocation"]
        )
      )
    end
  end

  actions do
    # Written out rather than `defaults([:read])` to carry a description; the
    # pagination block must stay or it silently stops paginating.
    read :read do
      primary?(true)

      description("""
      The actor's own user row, plus the reads AshAuthentication performs while
      it signs someone in. Users who share an organization with the actor are
      `:for_shared_organization`.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    action :log_out_everywhere do
      description("Revokes every token the user holds, signing them out on every device.")

      argument :user, :struct do
        allow_nil?(false)
        description("The user to log out")
        public?(true)
        constraints(instance_of: __MODULE__)
      end

      run(AshAuthentication.AddOn.LogOutEverywhere.Action)
      touches_resources([__MODULE__, Lagrange.Accounts.Token])
    end

    # The accounts behind one organization's grants, for a roster. A member
    # can read a fellow member's email, so the filter is the named
    # organization only. `exists/2`, so an account appears once.
    read :for_shared_organization do
      description("The accounts holding a grant in one organization.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(exists(memberships, tenant_id == ^arg(:tenant_id))))
      prepare(build(sort: [email: :asc]))
    end

    read :get_by_subject do
      description("Get a user by the subject claim in a JWT")
      argument(:subject, :string, allow_nil?: false)
      get?(true)
      prepare(Lagrange.Accounts.User.Preparations.RefuseLocked)
      prepare(AshAuthentication.Preparations.FilterBySubject)
    end

    update :change_password do
      description("""
      Replaces a signed-in account's password, proving possession of the old one
      first. Accepts no attribute: the current password, the new one and its
      confirmation are all arguments, the confirmation must match, the current
      password is checked against the stored hash, and only the hash of the new
      one is written. Mints no token. Ends every other session of the person,
      in every organization, and keeps the one `session_token` names, the
      caller's (`accounts/FR-065`); without it, ends every session.
      """)

      require_atomic?(false)
      accept([])
      argument(:current_password, :string, sensitive?: true, allow_nil?: false)

      argument(:password, :string,
        sensitive?: true,
        allow_nil?: false,
        constraints: [min_length: 8]
      )

      argument(:password_confirmation, :string, sensitive?: true, allow_nil?: false)

      # The caller's session token, kept signed in (`accounts/FR-065`).
      argument(:session_token, :string, sensitive?: true, allow_nil?: true)

      validate(confirm(:password, :password_confirmation))

      validate(
        {AshAuthentication.Strategy.Password.PasswordValidation,
         strategy_name: :password, password_argument: :current_password}
      )

      # Each of the person's organizations judges it (`accounts/FR-061`).
      change(Lagrange.Accounts.User.Changes.JudgePassword)

      change({AshAuthentication.Strategy.Password.HashPasswordChange, strategy_name: :password})
      change(Lagrange.Accounts.User.Changes.EndOtherSessions)
    end

    update :change_locale do
      description("""
      Sets the language a person reads the product in (`accounts/FR-010`). The
      person's own choice when they make one in the product, and the browser's
      request on their first confirmed sign-in; an explicit choice is never
      overwritten by a later request's header.
      """)

      accept([])

      argument :locale, Lagrange.Accounts.Locale do
        allow_nil?(false)
      end

      change(set_attribute(:locale, arg(:locale)))
    end

    update :decline_passkey_offer do
      description("Stops the passkey offer for 90 days, on every browser.")
      accept([])
      change(set_attribute(:passkey_offer_declined_at, &DateTime.utc_now/0))
    end

    update :grant_platform_role do
      description("""
      Gives a user a platform role (`accounts/FR-020`). Reachable only from the
      operator command `mix lagrange.accounts.grant_role` and its release
      counterpart; recorded in `Lagrange.Accounts.Event` with the previous role.
      """)

      accept([])
      require_atomic?(false)

      argument :role, :atom do
        allow_nil?(false)
        constraints(one_of: [:curator])
      end

      change(Lagrange.Accounts.User.Changes.RecordPreviousRole)
      change(set_attribute(:platform_role, arg(:role)))
    end

    update :revoke_platform_role do
      description("""
      Takes a user's platform role away (`accounts/FR-020`). Takes effect on the
      person's next request without signing them out (`accounts/FR-021`).
      """)

      accept([])
      require_atomic?(false)

      change(Lagrange.Accounts.User.Changes.RecordPreviousRole)
      change(set_attribute(:platform_role, nil))
    end

    update :lock_sign_in do
      description("""
      Stops a person signing in (`accounts/FR-022`). Sets the lock, revokes
      every token stored for them in the same transaction so each open
      session's next request is signed out, and after commit sends their open
      LiveViews to sign-in. Memberships, projects and designs are untouched.
      An operator's act, with a reason, audited.
      """)

      accept([])
      require_atomic?(false)

      argument :reason, :string do
        allow_nil?(false)
      end

      change(set_attribute(:sign_in_locked_at, &DateTime.utc_now/0))
      change(set_attribute(:sign_in_locked_reason, arg(:reason)))
      change(Lagrange.Accounts.User.Changes.EndSessions)
      change(Lagrange.Resource.Changes.Audit)
    end

    update :unlock_sign_in do
      description("""
      Lets a locked person sign in again (`accounts/FR-022`). Sessions the lock
      ended stay ended. An operator's act, with a reason, audited.
      """)

      accept([])
      require_atomic?(false)

      argument :reason, :string do
        allow_nil?(false)
      end

      # Atomic, not `set_attribute`: on a row read before the lock, `nil` is no
      # change from the loaded value and would never be written.
      change(atomic_update(:sign_in_locked_at, nil))
      change(atomic_update(:sign_in_locked_reason, nil))
      change(Lagrange.Resource.Changes.Audit)
    end

    read :sign_in_with_password do
      description("Attempt to sign in using a email and password.")
      get?(true)

      argument :email, :ci_string do
        description("The email to use for retrieving the user.")
        allow_nil?(false)
      end

      argument :password, :string do
        description("The password to check for the matching user.")
        allow_nil?(false)
        sensitive?(true)
      end

      prepare({Lagrange.Accounts.User.Preparations.RefuseUnlistedMethod, method: :password})
      prepare(Lagrange.Accounts.User.Preparations.RefuseLocked)
      prepare(Lagrange.Accounts.User.Preparations.NotOperatorAccount)
      # validates the provided email and password and generates a token
      prepare(AshAuthentication.Strategy.Password.SignInPreparation)

      metadata :token, :string do
        description("A JWT that can be used to authenticate the user.")
        allow_nil?(false)
      end
    end

    read :sign_in_with_passkey do
      description("Attempt to sign in with a passkey (`accounts/FR-028`).")
      get?(true)

      argument :challenge_id, :uuid do
        allow_nil?(false)
      end

      argument :response, :map do
        allow_nil?(false)
        sensitive?(true)
      end

      prepare({Lagrange.Accounts.User.Preparations.RefuseUnlistedMethod, method: :passkey})
      prepare(Lagrange.Accounts.User.Preparations.RefuseLocked)
      prepare(Lagrange.Accounts.User.Preparations.NotOperatorAccount)
      filter(expr(not is_nil(confirmed_at)))
      prepare({Lagrange.Passkeys.Preparations.VerifyPasskey, strategy: :passkey})

      metadata :token, :string do
        allow_nil?(false)
      end
    end

    read :sign_in_with_token do
      # In the generated sign in components, we validate the
      # email and password directly in the LiveView
      # and generate a short-lived token that can be used to sign in over
      # a standard controller action, exchanging it for a standard token.
      # This action performs that exchange. If you do not use the generated
      # liveviews, you may remove this action, and set
      # `sign_in_tokens_enabled? false` in the password strategy.

      description("Attempt to sign in using a short-lived sign in token.")
      get?(true)

      argument :token, :string do
        description("The short-lived sign in token.")
        allow_nil?(false)
        sensitive?(true)
      end

      prepare({Lagrange.Accounts.User.Preparations.RefuseUnlistedMethod, method: :password})
      prepare(Lagrange.Accounts.User.Preparations.RefuseLocked)
      prepare(Lagrange.Accounts.User.Preparations.NotOperatorAccount)
      # validates the provided sign in token and generates a token
      prepare(AshAuthentication.Strategy.Password.SignInWithTokenPreparation)

      metadata :token, :string do
        description("A JWT that can be used to authenticate the user.")
        allow_nil?(false)
      end
    end

    create :register_with_password do
      description("Register a new user with a email and password.")

      argument :email, :ci_string do
        allow_nil?(false)
      end

      argument :password, :string do
        description("The proposed password for the user, in plain text.")
        allow_nil?(false)
        constraints(min_length: 8)
        sensitive?(true)
      end

      argument :password_confirmation, :string do
        description("The proposed password for the user (again), in plain text.")
        allow_nil?(false)
        sensitive?(true)
      end

      # Sets the email from the argument
      change(set_attribute(:email, arg(:email)))
      change(set_attribute(:locale, &Lagrange.Accounts.Locale.current/0))

      validate(match(:email, ~r/^[^@\s]+@[^@\s]+\.[^@\s]+$/),
        message: "is not an email address"
      )

      # The studio accounts' domain is nobody's to register.
      validate({Lagrange.Accounts.User.Validations.NotOperatorAccount, check: :address})

      # Registration by invitation only admits an invited address (`accounts/FR-059`).
      validate(Lagrange.Accounts.User.Validations.RegistrationOpen)

      # Hashes the provided password
      change(AshAuthentication.Strategy.Password.HashPasswordChange)

      # Generates an authentication token for the user
      change(AshAuthentication.GenerateTokenChange)

      # validates that the password matches the confirmation
      validate(AshAuthentication.Strategy.Password.PasswordConfirmationValidation)

      metadata :token, :string do
        description("A JWT that can be used to authenticate the user.")
        allow_nil?(false)
      end
    end

    action :request_password_reset_token do
      description("Send password reset instructions to a user if they exist.")

      argument :email, :ci_string do
        allow_nil?(false)
      end

      # creates a reset token and invokes the relevant senders
      run({AshAuthentication.Strategy.Password.RequestPasswordReset, action: :get_by_email})
    end

    # The password reset request looks the address up
    # here, so a studio account is not found, as for an unknown address.
    read :get_by_email do
      description("Looks up a customer account by its email")
      get_by(:email)
      prepare(Lagrange.Accounts.User.Preparations.NotOperatorAccount)
    end

    create :provision_for_operator do
      description("""
      The studio account of one operator (`operators/FR-010`): the reserved
      address, no password, confirmed, and a membership in the operator's
      house tenant. Called only by `Lagrange.Operators.Changes.ProvisionStudioAccount`
      and `Lagrange.Operators.studio_account/1`; idempotent on `unique_operator`.
      """)

      accept([])
      upsert?(true)
      upsert_identity(:unique_operator)
      upsert_fields([])

      argument :operator_id, :uuid do
        allow_nil?(false)
      end

      argument :house_tenant_id, :uuid do
        allow_nil?(false)
      end

      change(set_attribute(:operator_id, arg(:operator_id)))
      change(Lagrange.Accounts.User.Changes.ProvisionOperatorAccount)
    end

    read :for_operator do
      description("The studio account of one operator (`operators/FR-010`), if it has one.")
      argument(:operator_id, :uuid, allow_nil?: false)
      get?(true)
      filter(expr(operator_id == ^arg(:operator_id)))
    end

    read :abandoned_registrations do
      description("""
      Accounts never confirmed, registered before `registered_before`, with no
      membership and no unexpired stored token (`accounts/FR-084`).
      """)

      argument(:registered_before, :uuid, allow_nil?: false)

      filter(
        expr(
          is_nil(confirmed_at) and is_nil(operator_id) and id < ^arg(:registered_before) and
            not exists(memberships, true) and
            not exists(
              Lagrange.Accounts.Token,
              subject == "user?id=" <> type(parent(id), :string) and expires_at > now()
            )
        )
      )
    end

    destroy :discard_unconfirmed do
      description("Removes an account whose address was never confirmed (`accounts/FR-084`).")
      require_atomic?(false)
      validate(attribute_equals(:confirmed_at, nil))
    end

    update :end_operator_sessions do
      description("""
      Ends every session of an operator's studio account when the operator is
      disabled (`operators/FR-002/S4`): its stored tokens, the handoff tokens
      among them, are revoked and its open studio views leave.
      """)

      accept([])
      require_atomic?(false)
      validate(present(:operator_id))
      change(Lagrange.Accounts.User.Changes.EndSessions)
    end

    # The one user of a self-contained local deployment, driven only by
    # `Lagrange.Accounts.LocalIdentity` (which explains why it is separate).
    create :establish_local_identity do
      description("Create the single local user of a self-contained deployment.")

      argument :email, :ci_string do
        allow_nil?(false)
      end

      argument :password, :string do
        description("Generated on this machine by the caller; never transmitted.")
        allow_nil?(false)
        constraints(min_length: 8)
        sensitive?(true)
      end

      change(set_attribute(:email, arg(:email)))

      # `strategy_name:` is required: the change infers its hash provider only
      # for actions the password strategy generated, and raises without it.
      change({AshAuthentication.Strategy.Password.HashPasswordChange, strategy_name: :password})

      # No `GenerateTokenChange`: this is not a sign-in, and a token here would
      # be an unrequested credential.
    end

    update :reset_password_with_token do
      description("""
      Sets a new password on the strength of a reset token instead of the old
      password, for the account that can no longer supply one. The token is
      validated first, the new password must match its confirmation, only its
      hash is written, and an authentication token is generated — so a
      successful reset also signs the account in.
      """)

      argument :reset_token, :string do
        allow_nil?(false)
        sensitive?(true)
      end

      argument :password, :string do
        description("The proposed password for the user, in plain text.")
        allow_nil?(false)
        constraints(min_length: 8)
        sensitive?(true)
      end

      argument :password_confirmation, :string do
        description("The proposed password for the user (again), in plain text.")
        allow_nil?(false)
        sensitive?(true)
      end

      # validates the provided reset token
      validate(AshAuthentication.Strategy.Password.ResetTokenValidation)
      validate(Lagrange.Accounts.User.Validations.NotLocked)
      validate(Lagrange.Accounts.User.Validations.NotOperatorAccount)

      # validates that the password matches the confirmation
      validate(AshAuthentication.Strategy.Password.PasswordConfirmationValidation)

      # Each of the person's organizations judges it (`accounts/FR-061`).
      change(Lagrange.Accounts.User.Changes.JudgePassword)

      # Hashes the provided password
      change(AshAuthentication.Strategy.Password.HashPasswordChange)

      # Generates an authentication token for the user
      change(AshAuthentication.GenerateTokenChange)
      change(Lagrange.Accounts.User.Changes.NoteFirstConfirmation)
      change(Lagrange.Accounts.User.Changes.SignInAfterCommit)
    end

    # Declared here, not left to the transformers, only so the sign-in lock
    # can sit on it; otherwise the shape the transformers would build.
    read :sign_in_with_remember_me do
      description("Attempt to sign in using a remember me token.")
      get?(true)

      argument :token, :string do
        description("The remember me token for authenticating")
        allow_nil?(false)
        sensitive?(true)
      end

      prepare(Lagrange.Accounts.User.Preparations.RefuseLocked)
      prepare(Lagrange.Accounts.User.Preparations.NotOperatorAccount)
      prepare(AshAuthentication.Strategy.RememberMe.SignInPreparation)

      metadata :token, :string do
        description("A JWT that can be used to authenticate the user")
        allow_nil?(false)
      end
    end

    update :confirm do
      description("Confirms the address the mailed link was sent to, and signs in.")
      accept([:email])
      require_atomic?(false)

      argument :confirm, :string do
        allow_nil?(false)
        public?(true)
      end

      validate(Lagrange.Accounts.User.Validations.NotLocked)
      change(AshAuthentication.AddOn.Confirmation.ConfirmChange)
      change(AshAuthentication.GenerateTokenChange)

      metadata :token, :string do
        allow_nil?(false)
      end
    end
  end

  identities do
    identity(:unique_email, [:email])
    # One studio account per operator. Customers hold nil,
    # which a unique index never compares.
    identity(:unique_operator, [:operator_id])
  end

  aggregates do
    # The organizations a person belongs to, by name, for the admin's user list.
    list :organization_names, [:memberships, :tenant], :name do
      public?(true)
      sort(name: :asc)
    end

    # `authorize?(false)`: tokens are AshAuthentication's alone to read, and
    # the admin needs only the newest one's time, never the token.
    max :last_signed_in_at, :session_tokens, :created_at do
      public?(true)
      authorize?(false)
    end
  end

  calculations do
    # a customer with no passkey who has not declined the
    # offer in the last 90 days.
    calculate :passkey_offer?,
              :boolean,
              expr(
                is_nil(operator_id) and not exists(passkeys, true) and
                  (is_nil(passkey_offer_declined_at) or passkey_offer_declined_at < ago(90, :day))
              ) do
      public?(true)
    end
  end
end
