defmodule Lagrange.Hosting.Mail.Outcome do
  @moduledoc """
  What became of one message or text an application sent (`sandbox/FR-1565`,
  `sandbox/FR-1566`, `platform/FR-344`): `sent`, `held`, `refused`,
  `expired`, `failed`, or `not_sent` for a text with no provider.

  A row names how many recipients a message had and never an address. A held
  mail keeps its message in `held_message` until it leaves the hold; every
  other row has none.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  alias Lagrange.Hosting.ApplicationSecret.Changes

  postgres do
    table("hosting_mail_outcomes")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_mail_outcomes_owner_ref_id_index",
        concurrently: true
      )

      index([:project_ref, :channel, :outcome, :at], name: "hosting_mail_outcomes_count_index")
    end
  end

  policies do
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :channel, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:mail, :sms])
    end

    attribute :outcome, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:sent, :held, :refused, :expired, :failed, :not_sent])
    end

    attribute :recipients, :integer do
      allow_nil?(false)
      public?(true)
      default(1)
    end

    attribute :reason, :string do
      public?(true)
      constraints(trim?: false, allow_empty?: true)
    end

    attribute :at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      description("When the application submitted it.")
    end

    attribute :sent_at, :utc_datetime_usec do
      public?(true)
      description("When the relay accepted it.")
    end

    attribute :held_message, :binary do
      description("`{from, recipients, raw}` while held, otherwise nil.")
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every outcome; policies narrow it to the actor's.")
    end

    read :for_project do
      description("A project's outcomes, newest first.")

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
      prepare(build(sort: [at: :desc, id: :desc]))
    end

    read :sent_between do
      description("The project's mail the relay accepted from `from` up to, not including, `to`.")

      argument(:project_ref, :uuid, allow_nil?: false)
      argument(:from, :utc_datetime_usec, allow_nil?: false)
      argument(:to, :utc_datetime_usec, allow_nil?: false)

      filter(
        expr(
          project_ref == ^arg(:project_ref) and channel == :mail and outcome == :sent and
            sent_at >= ^arg(:from) and sent_at < ^arg(:to)
        )
      )
    end

    read :held do
      description("Held mail, oldest first; with `project_ref`, one project's.")
      argument(:project_ref, :uuid)

      filter(
        expr(
          channel == :mail and outcome == :held and
            (is_nil(^arg(:project_ref)) or project_ref == ^arg(:project_ref))
        )
      )

      prepare(build(sort: [at: :asc, id: :asc]))
    end

    create :record do
      description("Records one outcome.")

      accept([:channel, :outcome, :recipients, :reason, :at, :sent_at, :held_message])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(Changes.OwnFromProject)
    end

    update :settle do
      description("Moves a held message to its final outcome and drops the message.")
      accept([:outcome, :reason, :sent_at])
      change(set_attribute(:held_message, nil))
    end
  end
end
