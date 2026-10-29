defmodule Lagrange.Operators.Operator do
  @moduledoc """
  A member of platform staff who signs in to the admin app.

  Created by email from the deployment, with no password
  (the release's `create_operator/1`). The printed enrollment link is spent by
  `:enroll`, which sets the password and the TOTP secret together. Signing in
  needs both, in one request (`:sign_in_with_password`), and five failures
  lock the row for 15 minutes.
  """
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Operators,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshAuthentication, Lagrange.Passkeys.Strategy, Lagrange.Resource]

  alias Lagrange.Operators.Changes
  alias Lagrange.Operators.Preparations

  postgres do
    table("operators")

    custom_indexes do
      index([:house_tenant_id], name: "operators_house_tenant_id_index")
    end
  end

  policies do
    # Ahead of the library's bypass, which every strategy call carries: a
    # failing policy forbids whatever follows it.
    policy action([:sign_in_with_password, :enroll]) do
      forbid_unless(Lagrange.Operators.Checks.PasswordAuthEnabled)
      authorize_if(always())
    end

    # The enrollment token is the credential, whatever the password flag says.
    policy action(:enroll_with_passkey) do
      authorize_if(always())
    end

    # The library's own reads (`get_by_subject` on every request, sign-in).
    bypass AshAuthentication.Checks.AshAuthenticationInteraction do
      authorize_if(always())
    end

    # The admin's operator list. Every other write is the deployment's,
    # through the release with `authorize?: false`, or the strategies'.
    policy action_type(:read) do
      authorize_if(Lagrange.Operators.Checks.ActorIsOperator)
    end

    policy action([:grant_agent_configuration, :revoke_agent_configuration]) do
      forbid_unless(Lagrange.Operators.Checks.RecentSecondFactor)
      authorize_if(actor_attribute_equals(:configures_agents?, true))
    end
  end

  authentication do
    tokens do
      enabled?(true)
      token_resource(Lagrange.Operators.Token)
      signing_secret(Lagrange.Secrets)
      store_all_tokens?(true)
      require_token_presence_for_authentication?(true)
      # The absolute session bound.
      token_lifetime({30, :days})
    end

    strategies do
      password :password do
        identity_field(:email)
        hash_provider(AshAuthentication.BcryptProvider)
        # An operator is created by the deployment, never by a form.
        registration_enabled?(false)
        sign_in_tokens_enabled?(false)
      end

      passkey :passkey do
        relying_party(:admin)
        user_verification(:required)
        passkey_resource(Lagrange.Operators.Passkey)
        challenge_resource(Lagrange.Operators.PasskeyChallenge)
        sign_in_action_name(:sign_in_with_passkey)
      end
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "an operator is a platform identity and belongs to no tenant " <>
        "(operators/FR-001); house_tenant_id is a link, not a scope"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :email, :ci_string do
      allow_nil?(false)
      public?(true)
    end

    # Null until the enrollment link is followed.
    attribute :hashed_password, :string do
      allow_nil?(true)
      sensitive?(true)
    end

    attribute :disabled_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
      writable?(false)
    end

    # The tenant operator work runs as. A bare uuid, like
    # `Tenant.created_by_id`: the foreign key is in the migration.
    attribute :house_tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
      writable?(false)
    end

    # Encrypted by `Lagrange.Operators.Totp`; null until enrollment.
    attribute :totp_secret, :binary do
      allow_nil?(true)
      sensitive?(true)
      writable?(false)
    end

    # The step of the last accepted code; a code at or before it is refused.
    attribute :totp_last_step, :integer do
      allow_nil?(true)
      writable?(false)
    end

    # Consecutive failures and the lock they set.
    attribute :failed_sign_ins, :integer do
      allow_nil?(false)
      default(0)
      writable?(false)
    end

    # May publish agent profiles, tier bindings and plan caps
    # (`admin-console/FR-023`). Set only by the grant and revoke actions.
    attribute :configures_agents?, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
      writable?(false)
    end

    attribute :locked_until, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
      writable?(false)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every operator. The admin's operator list; operators only.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :by_email do
      description("One operator by email, for the release commands.")
      get_by(:email)
    end

    read :get_by_subject do
      description("Get an operator by the subject claim in a JWT.")
      argument(:subject, :string, allow_nil?: false)
      get?(true)
      filter(expr(is_nil(disabled_at)))
      prepare(AshAuthentication.Preparations.FilterBySubject)
    end

    read :sign_in_with_password do
      description("""
      Signs an operator in with the password and a TOTP code, in one request.
      A locked operator matches no row, so it is refused before
      anything is checked; the code is checked after the password, so a
      wrong password never spends it, and a token minted for a matching
      password is revoked when the code is refused. Every refusal is the same
      `AuthenticationFailed`.
      """)

      get?(true)
      filter(expr(is_nil(disabled_at) and (is_nil(locked_until) or locked_until <= now())))

      argument :email, :ci_string do
        allow_nil?(false)
      end

      argument :password, :string do
        allow_nil?(false)
        sensitive?(true)
      end

      argument :totp_code, :string do
        sensitive?(true)
      end

      prepare(AshAuthentication.Strategy.Password.SignInPreparation)
      prepare(Preparations.VerifyTotp)
      prepare(Preparations.Throttle)

      metadata :token, :string do
        description("A JWT that authenticates the operator.")
        allow_nil?(false)
      end
    end

    read :sign_in_with_passkey do
      description(
        "Signs an operator in with a passkey, which is both factors (`operators/FR-014`)."
      )

      get?(true)
      filter(expr(is_nil(disabled_at) and (is_nil(locked_until) or locked_until <= now())))

      argument :challenge_id, :uuid do
        allow_nil?(false)
      end

      argument :response, :map do
        allow_nil?(false)
        sensitive?(true)
      end

      prepare(
        {Lagrange.Passkeys.Preparations.VerifyPasskey,
         strategy: :passkey, on_regression: Lagrange.Operators.OwnActs}
      )

      prepare(Preparations.Throttle)

      metadata :token, :string do
        description("A JWT that authenticates the operator.")
        allow_nil?(false)
      end
    end

    create :create do
      description("""
      Creates an operator with no password, linked to the house tenant, which
      it provisions when there is none. The deployment's only way in:
      it accepts the email and nothing else.
      """)

      accept([:email])
      change(Changes.LinkHouseTenant)
      change(Changes.ProvisionStudioAccount)
      change(Changes.RecordOwnAct)
    end

    update :enroll do
      description("""
      Sets the first password and the TOTP secret from a single-use enrollment
      token. The code must verify against the secret before the
      token is spent; a wrong code leaves the link usable.
      """)

      accept([])
      require_atomic?(false)

      argument :token, :string do
        allow_nil?(false)
        sensitive?(true)
      end

      argument :password, :string do
        allow_nil?(false)
        sensitive?(true)
        # NIST SP 800-63B: a floor, bcrypt's ceiling, no composition rules.
        constraints(min_length: 12, max_length: 72)
      end

      argument :totp_secret, :binary do
        allow_nil?(false)
        sensitive?(true)
      end

      argument :totp_code, :string do
        allow_nil?(false)
        sensitive?(true)
      end

      validate(absent(:disabled_at), message: "is disabled")
      validate(Lagrange.Operators.Validations.EnrollmentToken)
      change(Changes.EnrollSecondFactor)
      change({AshAuthentication.Strategy.Password.HashPasswordChange, strategy_name: :password})
      change(Changes.SpendEnrollmentToken)
      change(Changes.RecordOwnAct)
    end

    update :enroll_with_passkey do
      description("""
      Registers the operator's first passkey from a single-use enrollment
      token, setting no password and no TOTP secret.
      """)

      accept([])
      require_atomic?(false)

      argument :token, :string do
        allow_nil?(false)
        sensitive?(true)
      end

      argument :challenge_id, :uuid do
        allow_nil?(false)
      end

      argument :response, :map do
        allow_nil?(false)
        sensitive?(true)
      end

      validate(absent(:disabled_at), message: "is disabled")
      validate(Lagrange.Operators.Validations.EnrollmentToken)
      change(set_context(%{sign_in_method: :passkey}))
      change(Changes.EnrollPasskey)
      change(Changes.SpendEnrollmentToken)
      change(Changes.RecordOwnAct)
    end

    update :disable do
      description("""
      Takes an operator's access away at once: revokes every token it holds and
      disconnects its live admin sockets.
      """)

      accept([])
      require_atomic?(false)

      change(set_attribute(:disabled_at, &DateTime.utc_now/0))
      change(Changes.RevokeAccess)
      change(Changes.RecordOwnAct)
    end

    update :enable do
      description("""
      Returns an operator to the state of one that has not enrolled: no
      password, no second factor, no lock, and no token that existed before.
      The release then issues the enrollment link that sets them again, which
      is how a lost second factor is replaced (`operators/FR-015`).
      """)

      accept([])
      require_atomic?(false)

      change(set_attribute(:disabled_at, nil))
      change(set_attribute(:failed_sign_ins, 0))
      change(set_attribute(:locked_until, nil))
      change(set_attribute(:hashed_password, nil))
      change(set_attribute(:totp_secret, nil))
      change(set_attribute(:totp_last_step, nil))
      change(Changes.RevokeAccess)
      change(Changes.RecordOwnAct)
    end

    update :grant_agent_configuration do
      description("""
      Lets the operator publish agent profiles, tier bindings and plan caps.
      The deployment grants it through the release, and an operator holding
      it through the admin (`operators/FR-012`).
      """)

      accept([])
      require_atomic?(false)
      argument(:reason, :string, allow_nil?: true)
      change(set_attribute(:configures_agents?, true))
      change({Changes.RecordPermissionAct, permission: :configures_agents?})
    end

    update :revoke_agent_configuration do
      description("Takes the agent-configuration permission away.")
      accept([])
      require_atomic?(false)
      argument(:reason, :string, allow_nil?: true)
      change(set_attribute(:configures_agents?, false))
      change({Changes.RecordPermissionAct, permission: :configures_agents?})
    end

    update :register_failed_sign_in do
      description("""
      Counts one failed sign-in in a single statement, and at the fifth locks
      the operator for 15 minutes and resets the count. Called by
      `Preparations.Throttle` only, as a bulk atomic update.
      """)

      accept([])

      change(
        atomic_update(
          :locked_until,
          expr(
            if failed_sign_ins + 1 >= 5 do
              datetime_add(now(), 15, :minute)
            else
              locked_until
            end
          )
        )
      )

      change(
        atomic_update(
          :failed_sign_ins,
          expr(
            if failed_sign_ins + 1 >= 5 do
              0
            else
              failed_sign_ins + 1
            end
          )
        )
      )
    end

    update :register_sign_in do
      description("""
      Records an accepted code's step and clears the failure count.
      `Preparations.VerifyTotp` filters it on the step being newer than the
      stored one, so of two uses of one code exactly one wins. A passkey
      sign-in passes no step and leaves the stored one as it is.
      """)

      accept([])

      argument :step, :integer do
        allow_nil?(true)
      end

      change(
        atomic_update(
          :totp_last_step,
          expr(if is_nil(^arg(:step)), do: totp_last_step, else: ^arg(:step))
        )
      )

      change(atomic_update(:failed_sign_ins, expr(0)))
      change(atomic_update(:locked_until, expr(nil)))
    end
  end

  identities do
    identity(:unique_email, [:email])
  end

  calculations do
    # The owner the sandbox resources' owner check compares: an operator owns
    # what its house tenant owns, and nothing else.
    # `Lagrange.Operators.scope/1` fills it without a query.
    calculate :owner_ref, :string, expr(type(house_tenant_id, :string)) do
      public?(true)
    end
  end
end
