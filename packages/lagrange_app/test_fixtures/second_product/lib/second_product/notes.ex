defmodule SecondProduct.Notes do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource SecondProduct.Note
  end
end

defmodule SecondProduct.Note do
  @moduledoc false
  use Ash.Resource, domain: SecondProduct.Notes, data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  actions do
    defaults [:read]

    create :create do
      accept [:title, :pinned]
    end
  end

  attributes do
    uuid_primary_key :id
    attribute :title, :string, allow_nil?: false, public?: true
    attribute :pinned, :boolean, allow_nil?: false, public?: true
    attribute :body, :string, public?: true
  end
end
