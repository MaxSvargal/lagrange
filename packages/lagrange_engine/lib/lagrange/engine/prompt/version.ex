defmodule Lagrange.Engine.Prompt.Version do
  @moduledoc """
  One version of one prompt subject (`agents/FR-280`): layers 2 and 3 for a role or a named method, or
  the text of a partial. A role's version holds its identity and the method
  of every call, so all calls of a stage read one version.

  A row is never changed. `:publish` validates the version
  (`Lagrange.Engine.Prompt.Publish`), numbers it per subject and audits it with
  its note as the reason; `:current` is the newest version of each subject.
  Which version a stage uses is the `prompt` field of its resolved profile,
  so publishing a version changes no launch by itself.

  Platform configuration, with no tenant text: only operators read it, and
  only an operator granted `configures_agents?` publishes.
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
    table("engine_prompt_versions")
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
      "platform configuration: a prompt version holds only the platform's identity and " <>
        "method text, never a tenant's; no tenant actor reads or writes it"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :subject, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :version, :integer do
      allow_nil?(false)
      public?(true)
      writable?(false)
      constraints(min: 1)
    end

    attribute :identity, :string do
      allow_nil?(true)
      public?(true)
      constraints(trim?: false, allow_empty?: true)
    end

    attribute :methods, :map do
      allow_nil?(false)
      public?(true)
    end

    attribute :tuned_for, :atom do
      allow_nil?(true)
      public?(true)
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
      description("Every version of every subject, for operators.")
    end

    create :publish do
      description("""
      Publishes the next version of a subject: validated, numbered, digested
      and audited. A refused version writes nothing.
      """)

      accept([:subject, :identity, :methods, :tuned_for, :note, :author_id, :rolled_back_from])

      change(Lagrange.Engine.Prompt.Changes.Validate)

      change(
        {Lagrange.Engine.Profiles.Changes.Version,
         key: [:subject], content: [:identity, :methods]}
      )

      change(Lagrange.Resource.Changes.Audit)

      change(
        after_transaction(fn
          _changeset, {:ok, row}, _context ->
            Lagrange.Engine.Prompt.Versions.put(row)
            {:ok, row}

          _changeset, result, _context ->
            result
        end)
      )
    end

    read :current do
      description("The newest version of every subject.")

      filter(
        expr(
          not exists(
            Lagrange.Engine.Prompt.Version,
            subject == parent(subject) and version > parent(version)
          )
        )
      )

      prepare(build(sort: [subject: :asc]))
    end

    read :history do
      description("Every version of a subject, newest first.")

      argument :subject, :string do
        allow_nil?(false)
      end

      filter(expr(subject == ^arg(:subject)))
      prepare(build(sort: [version: :desc]))
    end

    read :by_version do
      description("One version of a subject: what a launch loads.")
      get?(true)

      argument :subject, :string do
        allow_nil?(false)
      end

      argument :version, :integer do
        allow_nil?(false)
      end

      filter(expr(subject == ^arg(:subject) and version == ^arg(:version)))
    end
  end

  identities do
    identity(:one_version_per_subject, [:subject, :version])
  end
end
