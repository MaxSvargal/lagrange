defmodule MyApp.Content.OrderLine do
  @moduledoc "One line of an order, as it was priced when the shopper checked out."

  use Ash.Resource, data_layer: :embedded

  attributes do
    attribute :name, :string, allow_nil?: false, public?: true
    attribute :unit_cents, :integer, allow_nil?: false, public?: true, constraints: [min: 0]
    attribute :quantity, :integer, allow_nil?: false, public?: true, constraints: [min: 1]
  end
end
