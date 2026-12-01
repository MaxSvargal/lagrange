defmodule Lagrange.ModelAccess.Tier do
  @moduledoc """
  One version of one tier's binding to a model, a provider and a backend
  kind (`model-access/FR-028`, `FR-051`): `fast`, `balanced` or `reasoning`, the same for
  every tenant. A versioned row; a rollback publishes an old binding again,
  naming it in `rolled_back_from`.

  A tier with no row keeps its shipped binding
  (`Lagrange.Engine.Profiles.Defaults.tiers/0`, this environment's `Cli.Args`
  configuration). `:publish` refuses a binding the catalog refuses, naming
  why; a row the running release's catalog refuses is stale, and
  `Lagrange.Engine.Profiles.Loader` keeps the shipped binding in its place.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_model_access,
    domain: Lagrange.ModelAccess,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Engine.Profiles.Changes

  postgres do
    table("model_tiers")
  end

  policies do
    policy action_type(:read) do
      authorize_if(Lagrange.Operators.Checks.ActorIsOperator)
    end

    policy action_type(:create) do
      forbid_unless(Lagrange.Operators.Checks.ActorIsOperator)
      authorize_if(actor_attribute_equals(:configures_agents?, true))
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("a platform-wide tier binding, the same for every tenant; operators only")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :name, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:fast, :balanced, :reasoning])
    end

    attribute :model, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :provider, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:anthropic, :bedrock, :vertex, :openai])
    end

    attribute :backend, :atom do
      allow_nil?(false)
      public?(true)
      default(:delegated_cli)
      constraints(one_of: [:delegated_cli, :api])
    end

    attribute :version, :integer do
      allow_nil?(false)
      public?(true)
      writable?(false)
      constraints(min: 1)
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

    attribute :digest, :string do
      allow_nil?(false)
      public?(true)
      writable?(false)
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
      description("Every version of every row, for operators.")
    end

    create :publish do
      description(
        "Binds a tier to a model on a provider and a backend kind, as its next version, if the catalog accepts it."
      )

      accept([:name, :model, :provider, :backend, :note, :author_id, :rolled_back_from])
      change(Changes.Validate)
      change({Changes.Version, key: [:name], content: [:model, :provider, :backend]})
      change(Lagrange.Operators.Changes.Audit)
    end

    read :current do
      description("The newest binding of every tier that has one.")

      filter(
        expr(
          not exists(
            Lagrange.ModelAccess.Tier,
            name == parent(name) and version > parent(version)
          )
        )
      )

      prepare(build(sort: [name: :asc]))
    end

    read :history do
      description("Every version of every tier's binding, newest first.")
      prepare(build(sort: [name: :asc, version: :desc]))
    end
  end

  identities do
    identity(:one_version_per_tier, [:name, :version])
  end
end
