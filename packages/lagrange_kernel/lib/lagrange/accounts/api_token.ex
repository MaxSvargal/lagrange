defmodule Lagrange.Accounts.ApiToken do
  @moduledoc """
  A member's API token for one tenant (`accounts/FR-038`, `accounts/FR-039`).

  The secret is returned once, in `__metadata__.secret` of `:issue`; the row
  keeps its first 12 characters and a SHA-256 of it. `:authenticate` finds a
  token by that hash alone, so it runs before any actor exists.
  """
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Accounts.ApiToken.Secret

  @vocabulary ~w(runs:read runs:write gates:write threads:read threads:write projects:read projects:write artifacts:read)

  @doc "The grants a token may carry."
  @spec vocabulary() :: [String.t()]
  def vocabulary, do: @vocabulary

  postgres do
    table("api_tokens")

    custom_indexes do
      index([:tenant_id, :id], name: "api_tokens_tenant_id_id_index", concurrently: true)
      index([:user_id], name: "api_tokens_user_id_index", all_tenants?: true, concurrently: true)
    end
  end

  policies do
    policy action(:authenticate) do
      authorize_if(always())
    end

    policy action(:by_secret_hash) do
      forbid_if(always())
    end

    policy action(:touch) do
      forbid_if(always())
    end

    policy action(:issue) do
      authorize_if(Lagrange.Accounts.Checks.ActorIsScopeMember)
    end

    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action(:revoke) do
      forbid_unless(Lagrange.Accounts.Checks.ActorIsScopeMember)
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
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

    attribute :name, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, max_length: 120, trim?: true)
    end

    attribute :prefix, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :secret_hash, :binary do
      allow_nil?(false)
      sensitive?(true)
    end

    attribute :scopes, {:array, :string} do
      allow_nil?(false)
      public?(true)
      default([])
      constraints(items: [match: ~r/\A(#{Enum.join(@vocabulary, "|")})\z/])
    end

    attribute :last_used_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    attribute :expires_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    attribute :revoked_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :user, Lagrange.Accounts.User do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    create :issue do
      description("""
      Issues a token for the scope's tenant, held by the acting member. The
      secret is in `__metadata__.secret` of the result and nowhere else.
      """)

      accept([:name, :scopes, :expires_at])
      change(relate_actor(:user))
      change(Lagrange.Accounts.ApiToken.Changes.GenerateSecret)
    end

    read :read do
      description("API tokens, filtered by the read policy to the scope's tenant.")
      primary?(true)
    end

    read :mine do
      description("The tenant's API tokens, newest first; never a secret.")
      prepare(build(sort: [inserted_at: :desc]))
    end

    read :by_secret_hash do
      description("The token with this secret hash, in any tenant. Read by `:authenticate` only.")
      multitenancy(:bypass)
      get?(true)

      argument :secret_hash, :binary do
        allow_nil?(false)
      end

      filter(expr(secret_hash == ^arg(:secret_hash)))
    end

    update :revoke do
      description("Revokes the token; it never authenticates again.")
      accept([])
      change(set_attribute(:revoked_at, &DateTime.utc_now/0))
    end

    update :touch do
      description("Records that the token was just used.")
      accept([])
      change(set_attribute(:last_used_at, &DateTime.utc_now/0))
    end

    action :authenticate, :struct do
      description("""
      The live token a presented secret names: not revoked, not expired.
      Records `last_used_at` at most once a minute.
      """)

      constraints(instance_of: __MODULE__)

      argument :secret, :string do
        allow_nil?(false)
        sensitive?(true)
      end

      run(fn input, _context -> Secret.authenticate(input.arguments.secret) end)
    end
  end

  identities do
    identity(:unique_secret_hash, [:secret_hash], all_tenants?: true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    global?(true)
  end
end
