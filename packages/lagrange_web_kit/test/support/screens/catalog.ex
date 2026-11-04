defmodule LagrangeWeb.Test.ScreenLayout do
  @moduledoc "The bare layout the screen tests draw Backpex in."
  use Phoenix.Component

  def translate({message, bindings}),
    do:
      Enum.reduce(
        bindings,
        message,
        &String.replace(&2, "%{#{elem(&1, 0)}}", to_string(elem(&1, 1)))
      )

  def screen(assigns) do
    ~H"""
    <main>
      <Backpex.HTML.Layout.flash_messages flash={@flash} />
      {render_slot(@inner_block)}
    </main>
    """
  end
end

defmodule LagrangeWeb.Test.Screens.Units do
  @moduledoc "The units screen, the card a unit reference links to (`web-shell/FR-413/S1`)."
  use LagrangeWeb.Screen, key: :units, area: "Catalog", path: "/catalog/units"

  backpex do
    resource(LagrangeWeb.Test.Catalog.Unit)
    layout({LagrangeWeb.Test.ScreenLayout, :screen})

    fields do
      field(:title)
    end
  end
end

defmodule LagrangeWeb.Test.Screens.Items.Archive do
  @moduledoc "Archives an item (`web-shell/FR-414/S1`)."
  use LagrangeWeb.Screen.Action, action: :archive, confirm: "Archive this item?"
end

defmodule LagrangeWeb.Test.Screens.Items do
  @moduledoc "The items screen: a name, a decimal price and a unit reference."
  use LagrangeWeb.Screen, key: :items, area: "Catalog", path: "/catalog/items"

  backpex do
    resource(LagrangeWeb.Test.Catalog.Item)
    layout({LagrangeWeb.Test.ScreenLayout, :screen})

    fields do
      field(:name)
      field(:price)

      field :unit do
        display_field(:title)
        live_resource(LagrangeWeb.Test.Screens.Units)
      end
    end

    item_actions do
      action(:archive, LagrangeWeb.Test.Screens.Items.Archive)
    end
  end
end
