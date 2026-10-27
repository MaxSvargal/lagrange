defmodule Lagrange.Webhooks.InboundReceipt do
  @moduledoc """
  One verified inbound event (`webhooks/FR-004`), unique per source and key,
  so a redelivered event is a duplicate and is handled once by the
  `:handle_inbound` effect.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Webhooks,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, Lagrange.Resource.Effects]

  postgres do
    table("webhook_inbound_receipts")
  end

  policies do
    policy always() do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "an inbound event arrives before any tenant is known; the source's " <>
        "handler resolves the tenant, and only operators read receipts"
    )
  end

  effects do
    effect(:handle_inbound,
      on: [:receive],
      run: Lagrange.Webhooks.Effects.HandleInbound,
      key: &Lagrange.Webhooks.Effects.HandleInbound.key/1,
      payload: &Lagrange.Webhooks.Effects.HandleInbound.payload/1,
      retry: 10
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :source, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :payload, :map do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every stored inbound event; operators only.")
    end

    create :receive do
      description("""
      Stores a verified event once per source and key; a second delivery of
      it changes nothing and records no second handling.
      """)

      accept([:source, :key, :payload])
      upsert?(true)
      upsert_identity(:one_per_key)
      upsert_fields([])
      upsert_condition(expr(false))
      return_skipped_upsert?(true)
    end
  end

  identities do
    identity(:one_per_key, [:source, :key])
  end
end
