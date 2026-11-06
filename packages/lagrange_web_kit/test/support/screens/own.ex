defmodule LagrangeWeb.Test.ShelvesLive do
  @moduledoc "The shelves screen's own LiveView (`web-shell/FR-428/S1`)."
  use Phoenix.LiveView

  def render(assigns) do
    ~H"""
    <main id="own-shelves">Shelves, drawn by their own page</main>
    """
  end
end

defmodule LagrangeWeb.Test.Screens.Shelves do
  @moduledoc "A screen that leaves the template for its own LiveView (`web-shell/FR-428/S1`)."
  use LagrangeWeb.Screen,
    key: :shelves,
    area: "Storage",
    path: "/storage/shelves",
    live_view: LagrangeWeb.Test.ShelvesLive

  backpex do
    resource(LagrangeWeb.Test.Catalog.Unit)
    layout({LagrangeWeb.Test.ScreenLayout, :screen})
    singular_name("Shelf")
    plural_name("Shelves")

    fields do
      field(:title)
    end
  end
end

defmodule LagrangeWeb.Test.Screens.PriceTag do
  @moduledoc "A field module of a screen's own, drawing a price as a tag (`web-shell/FR-428`)."
  use Backpex.Field, config_schema: []

  @impl Backpex.Field
  def render_value(assigns) do
    ~H"""
    <span class="price-tag">{@value}</span>
    """
  end

  @impl Backpex.Field
  defdelegate render_form(assigns), to: Backpex.Fields.Number
end

defmodule LagrangeWeb.Test.Screens.Prices do
  @moduledoc "A screen replacing the decimal drawing of one field with its own module."
  use LagrangeWeb.Screen, key: :prices, area: "Catalog", path: "/catalog/prices"

  backpex do
    resource(LagrangeWeb.Test.Catalog.Item)
    layout({LagrangeWeb.Test.ScreenLayout, :screen})

    fields do
      field(:name)

      field :price do
        module(LagrangeWeb.Test.Screens.PriceTag)
      end
    end
  end
end
