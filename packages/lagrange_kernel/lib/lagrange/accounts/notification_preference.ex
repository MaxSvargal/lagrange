defmodule Lagrange.Accounts.NotificationPreference do
  @moduledoc """
  One person's answer to "do you want to be told about this?", for one subject
  in one organization, on one channel (`accounts/FR-041`).

  No row means no mail, unless the product declares the subject `default:
  true`, which puts it on email until the person answers. Notifying paths ask
  `Lagrange.Accounts.Notification`.

  `tenant_id` is an ordinary attribute, never a `multitenancy` key, for the
  reason `Lagrange.Accounts.Membership` gives; the enqueue paths carry no tenant
  context either.

  `subject_ref` is an opaque value the subject's sender interprets (the
  builder's subjects hold a project id), never a relationship. A null means
  the subject is not about one thing (`:member_joined`).

  The subjects are the product's declaration and the platform's own
  (`platform/FR-035`); the channels are email and the product's available
  channels. A write of any other is refused; a stored row whose subject or
  channel is no longer declared still reads.

  No operator bypass, on purpose: nobody reads or writes another person's
  preferences.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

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

    attribute :channel, :atom do
      allow_nil?(false)
      default(:email)
      public?(true)
    end

    attribute :enabled, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
    end
  end

  relationships do
    belongs_to :user, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    # Deliberately no `defaults([:read])`: the actions below are all this
    # resource answers.

    create :set do
      description(
        "Records one person's answer for one subject in one organization. " <>
          "Setting the same preference again updates that record rather than adding one."
      )

      accept([:user_id, :tenant_id, :subject, :subject_ref, :channel, :enabled])

      # Asking twice is the same act, not an error or a second row, so
      # toggling a switch repeatedly is harmless.
      upsert?(true)
      upsert_identity(:unique_preference)

      # `user_id` is accepted rather than taken from the actor; the create
      # policy makes that safe and lets a write onto someone else be refused.
    end

    create :switch_on_unless_answered do
      description(
        "Turns one subject on for one channel unless the person already answered for that " <>
          "subject and channel, whose answer stands (`accounts/FR-045`)."
      )

      accept([:user_id, :tenant_id, :subject, :subject_ref, :channel])
      change(set_attribute(:enabled, true))

      upsert?(true)
      upsert_identity(:unique_preference)
      upsert_fields([])
      upsert_condition(expr(false))
      return_skipped_upsert?(true)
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

    read :on_channel do
      description("Every answer the acting person holds on one channel, in every organization.")

      argument :channel, :atom do
        allow_nil?(false)
      end

      filter(expr(channel == ^arg(:channel)))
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

    read :held_by do
      description(
        "One person's answers for one subject in one organization, every channel. " <>
          "Read by the notification path, which has no actor."
      )

      argument :user_id, :uuid do
        allow_nil?(false)
      end

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      argument :subject, :atom do
        allow_nil?(false)
      end

      argument :subject_ref, :uuid do
        allow_nil?(true)
      end

      filter(
        expr(
          user_id == ^arg(:user_id) and tenant_id == ^arg(:tenant_id) and
            subject == ^arg(:subject) and
            ((is_nil(^arg(:subject_ref)) and is_nil(subject_ref)) or
               subject_ref == ^arg(:subject_ref))
        )
      )
    end

    read :declined_email_for do
      description(
        "Everyone who turned one subject off on email in one organization. " <>
          "Read by the notification path for a subject that is on by default."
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

      filter(
        expr(
          tenant_id == ^arg(:tenant_id) and subject == ^arg(:subject) and channel == :email and
            enabled == false and
            ((is_nil(^arg(:subject_ref)) and is_nil(subject_ref)) or
               subject_ref == ^arg(:subject_ref))
        )
      )
    end

    read :declined_on do
      description(
        "Everyone who turned one subject off on any of `channels` in one organization. " <>
          "Read by the notification path for a subject with default channels (`accounts/FR-092`)."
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

      argument :channels, {:array, :atom} do
        allow_nil?(false)
      end

      filter(
        expr(
          tenant_id == ^arg(:tenant_id) and subject == ^arg(:subject) and
            channel in ^arg(:channels) and enabled == false and
            ((is_nil(^arg(:subject_ref)) and is_nil(subject_ref)) or
               subject_ref == ^arg(:subject_ref))
        )
      )
    end
  end

  identities do
    # One row per person per organization per subject per subject_ref per channel.
    # `nils_distinct?: false`: otherwise every `:member_joined` toggle (null
    # `subject_ref`) would add a row.
    identity(:unique_preference, [:user_id, :tenant_id, :subject, :subject_ref, :channel],
      nils_distinct?: false
    )
  end

  validations do
    validate({Lagrange.Accounts.Validations.Declared, field: :subject, among: :subjects})
    validate({Lagrange.Accounts.Validations.Declared, field: :channel, among: :channels})
  end
end
