defmodule MyApp.Accounts.Membership do
  @moduledoc "A person's place in an organization, with their role."

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Accounts,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "memberships"
    repo MyApp.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :join do
      description "Adds a person to an organization with a role."
      accept [:user_id, :organization_id, :role, :used_at]
    end

    update :change_role do
      description "Gives a member another role."
      accept [:role]
    end

    update :use do
      description "Records that the person switched to this organization."
      accept [:used_at]
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(user_id == ^actor(:id))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :role, :string do
      allow_nil? false
      public? true
    end

    attribute :used_at, :utc_datetime_usec do
      public? true
    end

    create_timestamp :inserted_at
    update_timestamp :updated_at
  end

  relationships do
    belongs_to :user, MyApp.Accounts.User do
      allow_nil? false
      public? true
    end

    belongs_to :organization, MyApp.Accounts.Organization do
      allow_nil? false
      public? true
    end
  end

  identities do
    identity :one_per_person, [:user_id, :organization_id]
  end
end
