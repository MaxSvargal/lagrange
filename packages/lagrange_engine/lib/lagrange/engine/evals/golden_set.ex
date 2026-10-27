defmodule Lagrange.Engine.Evals.GoldenSet do
  @moduledoc """
  One version of a golden set (`agents/FR-284`): the items a replay
  runs through two arms. An item is a recorded house-tenant run or an
  instruction an operator wrote, with its route; an `app_*` item names its
  base, a house-tenant project and a commit. No item holds another tenant's
  content (`Lagrange.Engine.Evals.Replays.Items`).

  A row is never changed. `:publish` writes the next version for its `name`;
  `:current` is the newest version of each set. Platform configuration:
  operators read it; only an operator granted `configures_agents?` publishes,
  and each publish is audited with its note as the reason.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_engine,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("engine_eval_golden_sets")
  end

  policies do
    policy action_type(:read) do
      authorize_if(Lagrange.Resource.Checks.ActorIsOperator)
    end

    policy action_type(:create) do
      forbid_unless(Lagrange.Resource.Checks.ActorIsOperator)
      authorize_if(actor_attribute_equals(:configures_agents?, true))
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform configuration: its items are house-tenant runs and operator-written " <>
        "instructions only, refused otherwise; no tenant actor reads or writes it"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :name, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1)
    end

    attribute :items, {:array, :map} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    attribute :version, :integer do
      allow_nil?(false)
      public?(true)
      writable?(false)
      constraints(min: 1)
    end

    attribute :digest, :string do
      allow_nil?(false)
      public?(true)
      writable?(false)
    end

    attribute :note, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1)
    end

    attribute :author_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :rolled_back_from, :integer do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every version of every golden set, for operators.")
    end

    create :publish do
      description("""
      Publishes the next version of a golden set: its items checked against
      the house tenant, numbered, digested and audited.
      """)

      accept([:name, :items, :note, :author_id, :rolled_back_from])

      change(Lagrange.Engine.Evals.Replays.Items)
      change({Lagrange.Engine.Profiles.Changes.Version, key: [:name], content: [:items]})
      change(Lagrange.Resource.Changes.Audit)
    end

    read :current do
      description("The newest version of every golden set.")

      filter(
        expr(
          not exists(
            Lagrange.Engine.Evals.GoldenSet,
            name == parent(name) and version > parent(version)
          )
        )
      )

      prepare(build(sort: [name: :asc]))
    end

    read :history do
      description("Every version of one golden set, newest first.")

      argument :name, :string do
        allow_nil?(false)
      end

      filter(expr(name == ^arg(:name)))
      prepare(build(sort: [version: :desc]))
    end
  end

  identities do
    identity(:one_version_per_golden_set, [:name, :version])
  end
end
