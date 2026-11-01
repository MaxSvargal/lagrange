defmodule MyApp.Accounts.Invitation do
  @moduledoc """
  A link that joins an organization. Only the token's SHA-256 is kept;
  the link is shown once, to the person who invited.
  """

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Accounts,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "invitations"
    repo MyApp.Repo
  end

  actions do
    defaults [:read]

    create :invite do
      description "Invites an email address to an organization with a role."
      accept [:email, :role, :organization_id, :invited_by_id, :token_hash, :expires_at]
    end

    update :accept do
      description "Marks the invitation used by the person who accepted it."
      accept [:accepted_at, :accepted_by_id]
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(
                     exists(
                       organization.memberships,
                       user_id == ^actor(:id) and role in ["owner", "admin"]
                     )
                   )
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :email, :ci_string do
      allow_nil? false
      public? true
    end

    attribute :role, :string do
      allow_nil? false
      public? true
    end

    attribute :token_hash, :string do
      allow_nil? false
      sensitive? true
    end

    attribute :expires_at, :utc_datetime_usec do
      allow_nil? false
      public? true
    end

    attribute :accepted_at, :utc_datetime_usec, public?: true

    create_timestamp :inserted_at
  end

  relationships do
    belongs_to :organization, MyApp.Accounts.Organization, allow_nil?: false, public?: true
    belongs_to :invited_by, MyApp.Accounts.User, allow_nil?: false, public?: true
    belongs_to :accepted_by, MyApp.Accounts.User, public?: true
  end

  identities do
    identity :unique_token, [:token_hash]
  end
end
