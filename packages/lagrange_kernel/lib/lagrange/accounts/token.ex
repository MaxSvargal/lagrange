defmodule Lagrange.Accounts.Token do
  @moduledoc "The tokens AshAuthentication issues and revokes for a user (`accounts`)."
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Accounts,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshAuthentication.TokenResource]

  postgres do
    table("tokens")

    custom_indexes do
      index([:subject, :purpose, :created_at],
        name: "tokens_subject_purpose_created_at_index",
        concurrently: true
      )
    end
  end

  policies do
    bypass(AshAuthentication.Checks.AshAuthenticationInteraction) do
      description("AshAuthentication can interact with the token resource")
      authorize_if(always())
    end
  end

  attributes do
    attribute :jti, :string do
      primary_key?(true)
      public?(true)
      allow_nil?(false)
      sensitive?(true)
    end

    attribute :subject, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :expires_at, :utc_datetime do
      allow_nil?(false)
      public?(true)
    end

    attribute :purpose, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :extra_data, :map do
      public?(true)
    end

    create_timestamp(:created_at)
    update_timestamp(:updated_at)
  end

  actions do
    # Written out rather than `defaults([:read])` only to carry a description;
    # drop the pagination block and it silently stops paginating.
    read :read do
      primary?(true)

      description("""
      Every token row. Only AshAuthentication reaches it, because its own
      interaction check is the single bypass this resource's policies admit.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :expired do
      description("Look up all expired tokens.")
      filter(expr(expires_at < now()))
    end

    read :get_token do
      description("Look up a token by JTI or token, and an optional purpose.")
      get?(true)
      argument(:token, :string, sensitive?: true)
      argument(:jti, :string, sensitive?: true)
      argument(:purpose, :string, sensitive?: false)

      prepare(AshAuthentication.TokenResource.GetTokenPreparation)
    end

    action :revoked?, :boolean do
      description("Returns true if a revocation token is found for the provided token")
      argument(:token, :string, sensitive?: true)
      argument(:jti, :string, sensitive?: true)

      run(AshAuthentication.TokenResource.IsRevoked)
    end

    create :revoke_token do
      description(
        "Revoke a token. Creates a revocation token corresponding to the provided token."
      )

      accept([:extra_data])
      argument(:token, :string, allow_nil?: false, sensitive?: true)

      change(AshAuthentication.TokenResource.RevokeTokenChange)
    end

    create :revoke_jti do
      description(
        "Revoke a token by JTI. Creates a revocation token corresponding to the provided jti."
      )

      accept([:extra_data])
      argument(:subject, :string, allow_nil?: false, sensitive?: true)
      argument(:jti, :string, allow_nil?: false, sensitive?: true)

      change(AshAuthentication.TokenResource.RevokeJtiChange)
    end

    create :store_token do
      description("Stores a token used for the provided purpose.")
      accept([:extra_data, :purpose])
      argument(:token, :string, allow_nil?: false, sensitive?: true)
      change(AshAuthentication.TokenResource.StoreTokenChange)
    end

    destroy :expunge_expired do
      description("Deletes expired tokens.")
      change(filter(expr(expires_at < now())))
    end

    update :revoke_all_stored_for_subject do
      description("Revokes all stored tokens for a specific subject.")
      accept([:extra_data])
      argument(:subject, :string, allow_nil?: false, sensitive?: true)
      change(AshAuthentication.TokenResource.RevokeAllStoredForSubjectChange)
    end

    read :read_expired do
      description("Look up all expired tokens, for the expunger.")
      filter(expr(expires_at < now()))
    end

    create :store_confirmation_changes do
      description("Stores the changes a confirmation token holds until it is confirmed.")
      accept([:extra_data, :purpose])
      argument(:token, :string, allow_nil?: false, sensitive?: true)
      change(AshAuthentication.TokenResource.StoreConfirmationChangesChange)
    end

    read :get_confirmation_changes do
      description("Looks up the changes a confirmation token holds, by its JTI.")
      get?(true)
      argument(:jti, :string, allow_nil?: false, sensitive?: true)
      prepare(AshAuthentication.TokenResource.GetConfirmationChangesPreparation)
    end
  end
end
