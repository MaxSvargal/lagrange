defmodule Lagrange.Accounts.ApiIdempotencyKey do
  @moduledoc """
  An `Idempotency-Key` an API token sent with a mutation, the fingerprint of
  the request it first came with, and the answer to replay (`api/FR-003`).
  Kept `config :lagrange_platform, Lagrange.Accounts.ApiIdempotencyKey, lifetime_seconds:`,
  24 hours by default; `:prune` removes the rest on its schedule
  (`platform/FR-026`).
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, AshOban]

  @lifetime_seconds 24 * 60 * 60

  @doc "When a key claimed now expires."
  @spec expires_at() :: DateTime.t()
  def expires_at do
    lifetime =
      Lagrange.Config.get_env(:lagrange_platform, __MODULE__, [])[:lifetime_seconds] ||
        @lifetime_seconds

    DateTime.add(DateTime.utc_now(), lifetime, :second)
  end

  postgres do
    table("api_idempotency_keys")

    custom_indexes do
      index([:tenant_id, :id],
        name: "api_idempotency_keys_tenant_id_id_index",
        concurrently: true
      )
    end
  end

  policies do
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(action(:prune_expired))
    end

    policy action(:prune) do
      forbid_if(always())
    end

    policy action_type([:create, :read, :update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  oban do
    scheduled_actions do
      schedule :prune, "23 * * * *" do
        action(:prune_expired)
        queue(:maintenance)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Accounts.ApiIdempotencyKey.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :token_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, max_length: 255)
    end

    attribute :fingerprint, :binary do
      allow_nil?(false)
      public?(true)
    end

    attribute :status, :integer do
      allow_nil?(true)
      public?(true)
    end

    attribute :body, :binary do
      allow_nil?(true)
      public?(true)
    end

    attribute :expires_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      description("The tenant's idempotency keys.")
      primary?(true)
    end

    create :claim do
      description(
        "Claims `key` for the token; a second claim of the same key fails on the identity."
      )

      accept([:token_id, :key, :fingerprint])

      change(set_attribute(:expires_at, &__MODULE__.expires_at/0))
    end

    read :by_key do
      description("The live claim of `key` by the token.")
      get?(true)

      argument :token_id, :uuid do
        allow_nil?(false)
      end

      argument :key, :string do
        allow_nil?(false)
      end

      filter(expr(token_id == ^arg(:token_id) and key == ^arg(:key) and expires_at > now()))
    end

    update :settle do
      description("Records the answer the claimed request got.")
      accept([:status, :body])
    end

    destroy :release do
      description("Frees the key after a request that failed on the platform's side.")
    end

    destroy :prune do
      description("Removes the keys past their lifetime, in every tenant.")
      change(filter(expr(expires_at <= now())))
    end

    action :prune_expired do
      description("Runs `:prune` in every tenant; the `:prune` schedule calls it.")
      run(Lagrange.Resource.Actions.Prune)
    end
  end

  identities do
    identity(:unique_token_key, [:token_id, :key])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    global?(true)
  end
end
