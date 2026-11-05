defmodule Lagrange.Engine.Profiles.Layer do
  @moduledoc """
  One version of one profile layer (`agents/FR-275`): the settings an
  operator, or the engine for one run, sets for a subject at a scope.

  A row is never changed. `:publish` writes the next version for its
  `(subject, scope_kind, scope_key)`; `:current` is the newest version of
  each, unless that version retired the layer. A rollback publishes an old
  version's settings again, naming it in `rolled_back_from`; retiring
  publishes an empty, `retired` version, so the history stays.

  Platform configuration: a tenant layer names its tenant as a value in
  `scope_key` for the resolver to match. No tenant reads or writes it.
  Operators read it; only an operator granted `configures_agents?`
  publishes, and each publish is audited with its note as the reason.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_engine,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Engine.Profiles.Changes

  postgres do
    table("engine_profile_layers")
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
      "platform configuration: a tenant layer names its tenant in scope_key for the " <>
        "resolver to match; no tenant actor reads or writes it"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :subject, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :scope_kind, Lagrange.Engine.Profiles.LayerKind do
      allow_nil?(false)
      public?(true)
    end

    # The plan, tenant id, route, arm or run the layer applies to; nil for
    # the global layer.
    attribute :scope_key, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :version, :integer do
      allow_nil?(false)
      public?(true)
      writable?(false)
      constraints(min: 1)
    end

    # The fields this layer sets, in their stored JSON form.
    attribute :settings, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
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

    attribute :retired, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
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
      description("""
      Publishes the next version of a layer: validated, numbered, digested
      and audited. A refused layer writes nothing.
      """)

      accept([
        :subject,
        :scope_kind,
        :scope_key,
        :settings,
        :note,
        :author_id,
        :retired,
        :rolled_back_from
      ])

      change(Changes.Validate)
      change(Lagrange.Engine.Evals.Experiments.LockedArm)

      change(
        {Changes.Version,
         key: [:subject, :scope_kind, :scope_key], content: [:settings, :retired]}
      )

      change(Lagrange.Resource.Changes.Audit)
    end

    read :current do
      description("The newest version of every layer that is not retired.")

      filter(
        expr(
          retired == false and
            not exists(
              Lagrange.Engine.Profiles.Layer,
              subject == parent(subject) and scope_kind == parent(scope_kind) and
                ((is_nil(scope_key) and is_nil(parent(scope_key))) or
                   scope_key == parent(scope_key)) and version > parent(version)
            )
        )
      )

      prepare(build(sort: [subject: :asc, scope_kind: :asc, scope_key: :asc]))
    end

    read :history do
      description("Every version of a subject's layers, newest first.")

      argument :subject, :string do
        allow_nil?(false)
      end

      argument(:scope_kind, :atom, allow_nil?: true)
      argument(:scope_key, :string, allow_nil?: true)

      filter(
        expr(
          subject == ^arg(:subject) and
            (is_nil(^arg(:scope_kind)) or scope_kind == ^arg(:scope_kind)) and
            (is_nil(^arg(:scope_key)) or scope_key == ^arg(:scope_key))
        )
      )

      prepare(build(sort: [scope_kind: :asc, scope_key: :asc, version: :desc]))
    end
  end

  identities do
    identity(:one_version_per_layer, [:subject, :scope_kind, :scope_key, :version],
      nils_distinct?: false
    )
  end
end
