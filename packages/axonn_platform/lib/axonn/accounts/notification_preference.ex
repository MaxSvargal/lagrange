defmodule Axonn.Accounts.NotificationPreference do
  @moduledoc """
  One person's answer to "do you want to be told about this?", for one subject
  in one organization.

  No row means no mail: a missing row and a row that is off are the same
  answer, and notifying paths ask `enabled_for`. Nothing falls back to a
  platform or organization default.

  `tenant_id` is an ordinary attribute, never a `multitenancy` key, for the
  reason `Axonn.Accounts.Membership` gives; the enqueue paths carry no tenant
  context either.

  `subject_ref` is an opaque value the subject's sender interprets (the
  builder's subjects hold a project id), never a relationship. A null means
  the subject is not about one thing (`:member_joined`).

  The subjects are the product's declaration and the platform's own
  (`platform/FR-035`). A write of any other is refused; a stored row whose
  subject is no longer declared still reads.

  No operator bypass, on purpose: nobody reads or writes another person's
  preferences.
  """
  use Ash.Resource,
    otp_app: :axonn,
    domain: Axonn.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource]

  postgres do
    table("notification_preferences")

    custom_indexes do
      index([:tenant_id, :id],
        name: "notification_preferences_tenant_id_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy action_type(:read) do
      # Only the actor's own records. With no actor, Ash refuses the read
      # outright; neither answer is "every row".
      authorize_if(expr(user_id == ^actor(:id)))
    end

    # A create has no persisted data to filter, so `relating_to_actor/1`
    # compares the `user_id` being written to the actor's id.
    policy action_type(:create) do
      authorize_if(relating_to_actor(:user))
    end
  end

  # Scoped by the person who holds the row, never by the organization it names.
  tenant_isolation do
    isolated?(false)

    reason(
      "a preference is scoped by the person who holds it rather than by the " <>
        "organization it names: tenant_id is a value on the row, and both " <>
        "policies filter on the acting person's own user_id"
    )
  end

  tenant_content do
    key(:tenant_id)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :subject, :atom do
      allow_nil?(false)
      public?(true)
    end

    attribute :subject_ref, :uuid do
      allow_nil?(true)
      public?(true)
    end

    attribute :enabled, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
    end
  end

  relationships do
    belongs_to :user, Axonn.Accounts.User do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    # Deliberately no `defaults([:read])`: the three actions below are all this
    # resource answers.

    create :set do
      description(
        "Records one person's answer for one subject in one organization. " <>
          "Setting the same preference again updates that record rather than adding one."
      )

      accept([:user_id, :tenant_id, :subject, :subject_ref, :enabled])

      # Asking twice is the same act, not an error or a second row, so
      # toggling a switch repeatedly is harmless.
      upsert?(true)
      upsert_identity(:unique_preference)

      # `user_id` is accepted rather than taken from the actor; the create
      # policy makes that safe and lets a write onto someone else be refused.
    end

    read :for_actor do
      description("Every notification preference the acting person holds for one organization.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      # No `user_id` filter here: the read policy already filters to
      # `user_id == ^actor(:id)`.
      filter(expr(tenant_id == ^arg(:tenant_id)))
      prepare(build(sort: [subject: :asc]))
    end

    read :enabled_for do
      description(
        "Everyone who asked to be told about one subject in one organization. " <>
          "Read by the notification path, which has no actor."
      )

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      argument :subject, :atom do
        allow_nil?(false)
      end

      argument :subject_ref, :uuid do
        allow_nil?(true)
      end

      # `enabled == true` is in the filter: absence and off are the same answer.
      #
      # The null pair is spelled out: `:member_joined` names no subject_ref,
      # and a plain equality against NULL matches nothing.
      filter(
        expr(
          tenant_id == ^arg(:tenant_id) and subject == ^arg(:subject) and
            enabled == true and
            ((is_nil(^arg(:subject_ref)) and is_nil(subject_ref)) or
               subject_ref == ^arg(:subject_ref))
        )
      )
    end
  end

  identities do
    # One row per person per organization per subject per subject_ref.
    # `nils_distinct?: false`: otherwise every `:member_joined` toggle (null
    # `subject_ref`) would add a row.
    identity(:unique_preference, [:user_id, :tenant_id, :subject, :subject_ref],
      nils_distinct?: false
    )
  end

  validations do
    validate({Axonn.Accounts.Validations.Declared, field: :subject, among: :subjects})
  end
end
