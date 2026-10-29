defmodule Lagrange.Accounts.Passkey do
  @moduledoc """
  A customer's passkey (`accounts/FR-029`). Sign-in reads it with `authorize?: false`;
  every other read and write is the owner's.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("passkeys")

    custom_indexes do
      index([:user_id])
    end

    references do
      reference(:user, on_delete: :delete)
    end
  end

  policies do
    policy action(:register) do
      forbid_unless(Lagrange.Accounts.Checks.ActorIsCustomer)
      authorize_if(always())
    end

    policy action([:read, :mine, :rename, :remove]) do
      authorize_if(relates_to_actor_via(:user))
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "an account belongs to no one tenant (see Lagrange.Accounts.User); the owner policy is the boundary"
    )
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
    belongs_to :user, Lagrange.Accounts.User do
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
         challenges: Lagrange.Accounts.PasskeyChallenge,
         owner: :user_id,
         relying_party: :studio,
         user_verification: "preferred"}
      )

      change(Lagrange.Accounts.Passkey.Changes.NotifyAdded)
    end

    read :mine do
      description("The actor's own passkeys, oldest first.")
      filter(expr(user_id == ^actor(:id)))
      prepare(build(sort: [inserted_at: :asc]))
    end

    update :rename do
      description("Renames a passkey.")
      accept([:name])
    end

    destroy :remove do
      description("Removes a passkey; it no longer signs anyone in.")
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
