defmodule MyApp.Content.OrderNumber do
  @moduledoc """
  The order numbers a provider that keys payments by an integer takes: one per key and generation, and a number once
  taken is never taken again.
  """

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Content,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "order_numbers"
    repo MyApp.Repo
  end

  actions do
    defaults [:read]

    create :take do
      description "Takes `number` for generation `generation` of `key`."
      accept [:key, :generation, :number]
    end

    read :current do
      description "The key's newest number."
      get? true
      argument :key, :string, allow_nil?: false
      filter expr(key == ^arg(:key))
      prepare build(sort: [generation: :desc], limit: 1)
    end
  end

  attributes do
    uuid_primary_key :id
    attribute :key, :string, allow_nil?: false, public?: true

    attribute :generation, :integer do
      allow_nil? false
      public? true
      constraints min: 0
    end

    attribute :number, :integer do
      allow_nil? false
      public? true
      constraints min: 1, max: 2_147_483_647
    end

    create_timestamp :taken_at, public?: true
  end

  identities do
    identity :unique_number, [:number]
    identity :one_number_per_generation, [:key, :generation]
  end
end
