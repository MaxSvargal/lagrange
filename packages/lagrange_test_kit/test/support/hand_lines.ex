# The resources `mix lagrange_test_kit.hand_lines` counts in its test (`testing/FR-1263`).
defmodule KitTest.HandLines.Shop do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource KitTest.HandLines.Note

    resource KitTest.HandLines.Order
  end
end

defmodule KitTest.HandLines.Note do
  @moduledoc false
  use Ash.Resource, domain: KitTest.HandLines.Shop, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
  end

  actions do
    defaults [:read]
    update :archive
  end

  code_interface do
    define :archive_note, action: :archive
  end
end

defmodule KitTest.HandLines.Order do
  @moduledoc false
  use Ash.Resource, domain: KitTest.HandLines.Shop, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
  end

  actions do
    defaults [:read]
  end
end
