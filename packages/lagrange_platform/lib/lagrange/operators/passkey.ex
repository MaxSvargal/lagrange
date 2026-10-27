defmodule Lagrange.Operators.Passkey do
  @moduledoc """
  An operator's passkey (`operators/FR-014`). Sign-in and enrollment write it with
  `authorize?: false`; adding or removing one otherwise needs a fresh step-up.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Operators,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("operator_passkeys")

    custom_indexes do
      index([:operator_id])
    end

    references do
      reference(:operator, on_delete: :delete)
    end
  end

  policies do
    policy action([:register, :remove]) do
      forbid_unless(Lagrange.Operators.Checks.RecentSecondFactor)
      forbid_unless(relates_to_actor_via(:operator))
      authorize_if(always())
    end

    policy action([:read, :mine, :rename]) do
      authorize_if(relates_to_actor_via(:operator))
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("an operator is a platform identity and belongs to no tenant (operators/FR-001)")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :credential_id, :binary do
      allow_nil?(false)
      public?(true)
    end

    attribute :public_key, :binary do
      allow_nil?(false)
    end

    attribute :sign_count, :integer do
      allow_nil?(false)
      default(0)
    end

    attribute :name, :string do
      allow_nil?(false)
      public?(true)
      constraints(max_length: 64, trim?: true)
    end

    attribute :aaguid, :binary do
      public?(true)
    end

    attribute :transports, {:array, :string} do
      public?(true)
    end

    attribute :backed_up?, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
    end

    attribute :last_used_at, :utc_datetime_usec do
      public?(true)
    end

    create_timestamp(:inserted_at, public?: true)
  end

  relationships do
    belongs_to :operator, Lagrange.Operators.Operator do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every passkey row; policies narrow it to the owner.")
    end

    create :register do
      description(
        "Adds a passkey from a verified registration response to a `:register` challenge."
      )

      accept([:name])
      allow_nil_input([:name])

      argument :challenge_id, :uuid do
        allow_nil?(false)
      end

      argument :response, :map do
        allow_nil?(false)
        sensitive?(true)
      end

      change(
        {Lagrange.Passkeys.Changes.Register,
         challenges: Lagrange.Operators.PasskeyChallenge,
         owner: :operator_id,
         relying_party: :admin,
         user_verification: "required"}
      )

      change(Lagrange.Operators.Passkey.Changes.RecordOwnAct)
    end

    read :mine do
      description("The actor's own passkeys, oldest first.")
      filter(expr(operator_id == ^actor(:id)))
      prepare(build(sort: [inserted_at: :asc]))
    end

    update :rename do
      description("Renames a passkey.")
      accept([:name])
    end

    destroy :remove do
      description("Removes a passkey; it no longer signs anyone in.")
      require_atomic?(false)
      validate(Lagrange.Operators.Passkey.Validations.NotLastWayIn, before_action?: true)
      change(Lagrange.Operators.Passkey.Changes.RecordOwnAct)
    end

    update :record_use do
      description(
        "Records a verified sign-in: the signature counter, the backup state and the time."
      )

      accept([:backed_up?])

      argument :sign_count, :integer do
        allow_nil?(false)
      end

      change(set_attribute(:sign_count, arg(:sign_count)))
      change(set_attribute(:last_used_at, &DateTime.utc_now/0))
    end
  end

  identities do
    identity(:unique_credential_id, [:credential_id])
  end
end
