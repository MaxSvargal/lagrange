defmodule MyApp.Notes.Note do
  @moduledoc "A note an organization keeps, isolated to its tenant."
  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Notes,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.TenantOwned],
    fragments: [Lagrange.Resource.PlatformRepo]

  postgres do
    table("notes")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :body, :string do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    defaults([:read, :destroy, create: [:body]])
  end

  policies do
    policy action_type([:read, :create, :destroy]) do
      authorize_if(always())
    end
  end
end
