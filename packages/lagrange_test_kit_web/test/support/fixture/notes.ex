defmodule Lagrange.TestKitWeb.Fixture.Notes do
  @moduledoc "The fixture product's domain: its notes."
  use Ash.Domain, otp_app: :lagrange_test_kit_web, validate_config_inclusion?: false

  resources do
    resource Lagrange.TestKitWeb.Fixture.Note
  end
end

defmodule Lagrange.TestKitWeb.Fixture.Note do
  @moduledoc "A titled note, held in ETS."
  use Ash.Resource, domain: Lagrange.TestKitWeb.Fixture.Notes, data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :title, :string, allow_nil?: false, public?: true, constraints: [max_length: 80]
  end

  actions do
    defaults [:read]

    create :create do
      accept [:title]
    end
  end
end
