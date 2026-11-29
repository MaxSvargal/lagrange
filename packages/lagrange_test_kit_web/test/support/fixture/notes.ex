defmodule Lagrange.TestKitWeb.Fixture.Notes do
  @moduledoc "The fixture product's domain: its notes."
  use Ash.Domain, otp_app: :lagrange_test_kit_web, validate_config_inclusion?: false

  def note_id(tenant),
    do:
      Ash.Seed.seed!(Lagrange.TestKitWeb.Fixture.Note, %{title: "Minutes", tenant_id: tenant}).id

  resources do
    resource Lagrange.TestKitWeb.Fixture.Note
  end
end

defmodule Lagrange.TestKitWeb.Fixture.Note do
  @moduledoc "A titled note of a tenant, or of none, held in ETS."
  use Ash.Resource, domain: Lagrange.TestKitWeb.Fixture.Notes, data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  multitenancy do
    strategy :attribute
    attribute :tenant_id
    global? true
  end

  attributes do
    uuid_primary_key :id
    attribute :tenant_id, :uuid
    attribute :title, :string, allow_nil?: false, public?: true, constraints: [max_length: 80]
  end

  actions do
    defaults [:read]

    create :create do
      accept [:title]
    end
  end
end
