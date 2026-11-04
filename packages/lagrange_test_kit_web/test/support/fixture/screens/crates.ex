defmodule Lagrange.TestKitWeb.Fixture.Screens.Crates.Archive do
  @moduledoc "Archives a crate, after asking."
  use LagrangeWeb.Screen.Action, action: :archive, confirm: "Archive this crate?"
end

defmodule Lagrange.TestKitWeb.Fixture.Screens.Crates do
  @moduledoc "The fixture product's one screen, declaring the item action `archive` (`testing/FR-1013/S1`)."
  use LagrangeWeb.Screen, key: :crates, area: "Stock", path: "/stock/crates"

  backpex do
    resource(Lagrange.TestKitWeb.Fixture.Stock.Crate)
    layout({Lagrange.TestKitWeb.Fixture.ScreenLayout, :screen})

    fields do
      field(:label)
    end

    item_actions do
      action(:archive, Lagrange.TestKitWeb.Fixture.Screens.Crates.Archive)
    end
  end
end
