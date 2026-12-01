defmodule Lagrange.ModelAccess.Credential do
  @moduledoc """
  A model-provider credential held for one tenant.

  Control-plane state only: it must never reach the execution plane, a
  sandbox, logs, run history, telemetry or metering. The launch point
  (`Lagrange.ModelAccess.Cli.Env.invocation_env/2`) keeps it to the child.

  The row lives in the public schema and survives offboarding so the
  credential stays revocable and auditable; tenant isolation rests entirely on
  the `policies` block.

  `secret` needs both protections: `AshSandbox.EncryptedSecret` covers the
  table, `sensitive? true` covers what Ash prints. Neither covers a changeset
  in flight (`inspect(changeset)`, `changeset.params`), so never inspect a
  credential changeset.

  `funding_source` (`:platform | :tenant`) is who supplied the credential, not
  what funded a run (`Cli.Events.funding_source/2`); conflating them
  misattributes spend. `Lagrange.Metering.ConsumptionRecord` maps it one way to
  `:platform_supplied` / `:tenant_supplied`; do not rename either side to match.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.ModelAccess,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshStateMachine, Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  postgres do
    table("model_credentials")

    custom_indexes do
      index([:tenant_ref, :id], name: "model_credentials_tenant_ref_id_index", concurrently: true)
    end

    identity_wheres_to_sql(unique_active_tenant_provider: "status = 'active'")
  end

  # The whole of tenant isolation: rows share the public schema.
  policies do
    # `Lagrange.Resource.OperatorAccess` prepends the platform-admin bypass.
    #
    # One policy over all action types, so writes also compare `tenant_ref`
    # (an opaque string) with the scope's tenant id.
    policy always() do
      authorize_if(expr(tenant_ref == ^context(:tenant_id)))
    end

    # An update also checks the stored row, not the one the caller hands over, so a row that is
    # not stored is refused as another tenant's row is (`verification/FR-013`).
    policy action_type(:update) do
      authorize_if(Lagrange.ModelAccess.Credential.StoredInTenant)
    end
  end

  # `:status`, not the default `:state`. `:active` is the only source, so
  # retiring a retired credential is refused.
  state_machine do
    initial_states([:active])
    default_initial_state(:active)
    state_attribute(:status)

    transitions do
      transition(:revoke, from: :active, to: :revoked)
      transition(:expire, from: :active, to: :expired)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    # Opaque string, never a foreign key; `Lagrange.Tenancy.Purge` removes the row
    # with its organization. `trim?: false` on opaque refs, since trimming would
    # make lookups silently miss.
    attribute :tenant_ref, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    # Free-form: providers are added by configuration, not by a new enum.
    attribute :provider, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    attribute :secret, AshSandbox.EncryptedSecret do
      allow_nil?(false)
      public?(true)
      sensitive?(true)
    end

    # Who supplied it: stored intent, so closed at two members.
    attribute :funding_source, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:platform, :tenant])
    end

    # `:revoked` and `:expired` stay separate so a refusal names the cause:
    # revoked needs a new credential, expired may only need renewal.
    attribute :status, :atom do
      allow_nil?(false)
      public?(true)
      default(:active)
      constraints(one_of: [:active, :revoked, :expired])
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    # Written out (not `defaults([:read])`) to carry a description; keep the
    # pagination block.
    read :read do
      primary?(true)
      description("Every credential the actor's scope may see.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    # Filters on `:active` in the action, so every caller inherits it: a
    # retired credential funds nothing.
    read :funding_for do
      description("The active credential funding one tenant's use of one provider.")

      argument :tenant_ref, :string do
        allow_nil?(false)
        constraints(trim?: false)
      end

      argument :provider, :string do
        allow_nil?(false)
        constraints(trim?: false)
      end

      filter(
        expr(
          tenant_ref == ^arg(:tenant_ref) and provider == ^arg(:provider) and status == :active
        )
      )
    end

    # Regardless of status, so a refusal can tell revoked from never
    # registered. Kept apart from `funding_for`, which answers who is paying.
    read :any_status_for do
      description(
        "Any credential held for one tenant/provider pair, revoked and expired ones included."
      )

      argument :tenant_ref, :string do
        allow_nil?(false)
        constraints(trim?: false)
      end

      argument :provider, :string do
        allow_nil?(false)
        constraints(trim?: false)
      end

      filter(expr(tenant_ref == ^arg(:tenant_ref) and provider == ^arg(:provider)))
    end

    create :register do
      description("Records the credential a tenant supplies for one provider.")

      accept([:tenant_ref, :provider, :secret, :funding_source])
    end

    # The secret changes, the row does not, so no superseded secret remains.
    update :rotate do
      description("Replaces the secret of an active credential in place, keeping the row.")

      accept([:secret])

      validate(attribute_equals(:status, :active),
        message: "a retired credential is not rotated; register a new one"
      )
    end

    # Separate actions so no caller can set `:active` through a retiring path;
    # both states are terminal.
    update :revoke do
      description("Retires a credential deliberately; it funds nothing afterwards.")

      accept([])
      change(transition_state(:revoked))
    end

    update :expire do
      description("Retires a credential the provider itself ended; it funds nothing afterwards.")

      accept([])
      change(transition_state(:expired))
    end
  end

  # One active credential per tenant and provider. Retired rows stay as the
  # record and sit beside the one that replaces them. No `pre_check_with`: it
  # breaks atomic updates (`MustBeAtomic`). The database enforces the identity.
  identities do
    identity(:unique_active_tenant_provider, [:tenant_ref, :provider],
      where: expr(status == :active)
    )
  end
end
