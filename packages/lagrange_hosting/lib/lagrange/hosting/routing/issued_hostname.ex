defmodule Lagrange.Hosting.Routing.IssuedHostname do
  @moduledoc """
  A hostname the proxy was confirmed to hold a certificate for
  (`routing/FR-057`). `Lagrange.Hosting.Routing.Pacing` writes one on confirmation and
  reads it when its memory holds no mark, so a restart, a deploy or another
  instance does not turn a renewal back into first-time issuance.

  Platform code reads and writes it with `authorize?: false`; no policy opens
  it to anyone.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting.Routing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("routing_issued_hostnames")
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "read on the TLS handshake before any tenant is known, by hostname alone; " <>
        "no tenant reads or writes it"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :hostname, :string do
      allow_nil?(false)
      public?(true)
    end

    update_timestamp(:confirmed_at)
  end

  actions do
    read :read do
      description("Every confirmed hostname.")
      primary?(true)
    end

    read :by_hostname do
      description("The confirmation for one hostname, if any.")
      get?(true)
      argument(:hostname, :string, allow_nil?: false)
      filter(expr(hostname == ^arg(:hostname)))
    end

    create :confirm do
      description("""
      Records that the proxy presents a certificate for `hostname`, at its first
      issuance. Upserts on the hostname, so issuing it again after its record
      was lost moves only `confirmed_at`.
      """)

      accept([:hostname])
      upsert?(true)
      upsert_identity(:unique_hostname)
      upsert_fields([:confirmed_at])
    end
  end

  identities do
    identity(:unique_hostname, [:hostname])
  end
end
