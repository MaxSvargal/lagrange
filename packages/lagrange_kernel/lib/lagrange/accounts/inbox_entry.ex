defmodule Lagrange.Accounts.InboxEntry do
  @moduledoc """
  One in-app notification in a person's inbox for one organization
  (`accounts/FR-087`): its subject, what it is about, its title, body and
  action (`accounts/FR-042`), and when it was read. A notification with a
  case key replaces the person's entry for that subject and case and marks
  it unread; without one it adds an entry.

  `keep` is the platform's write, made by the in-app channel adapter with
  `authorize?: false`; no actor may call it.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  @type t :: %__MODULE__{}

  postgres do
    table("inbox_entries")

    references do
      reference(:user, on_delete: :delete)
    end
  end

  policies do
    policy action(:keep) do
      forbid_if(always())
    end

    policy action_type(:read) do
      authorize_if(expr(user_id == ^actor(:id)))
    end
  end

  tenant_isolation do
    isolated?(true)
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

    attribute :subject_ref, :string do
      allow_nil?(true)
      public?(true)
      description("What the notification is about, as its sender names it.")
    end

    attribute :case_key, :string do
      allow_nil?(true)
      public?(true)
      description("Entries of one person with the same subject and case key are one entry.")
    end

    attribute :title, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :body, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :action, :map do
      allow_nil?(true)
      public?(true)
      description("A label and a URL the entry opens (`accounts/FR-042`).")
    end

    attribute :read_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :user, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  identities do
    # Nulls are distinct: an entry without a case key never merges.
    identity(:one_entry_per_case, [:user_id, :subject, :case_key])
  end

  actions do
    defaults([:read])

    create :keep do
      description("Keeps one notification in the recipient's inbox, unread.")
      accept([:user_id, :subject, :subject_ref, :case_key, :title, :body, :action])
      upsert?(true)
      upsert_identity(:one_entry_per_case)
      upsert_fields([:subject_ref, :title, :body, :action, :read_at, :updated_at])
      change(set_attribute(:read_at, nil))
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
