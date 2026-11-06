defmodule LagrangeWeb.Screen do
  @moduledoc """
  A product's screen over one Ash resource (`web-shell/FR-429`):
  `AshBackpex.LiveResource` with the actor the product's session signed in,
  and no list of refused actions, so create, edit and delete show whenever
  the resource's policies allow them.

      defmodule MyAppWeb.Screens.Items do
        use LagrangeWeb.Screen, key: :items, area: "Catalog", path: "/catalog/items"

        backpex do
          resource MyApp.Catalog.Item
          layout {MyAppWeb.Layouts, :screen}

          fields do
            field :name
            field :price
          end
        end
      end

  Fields, item actions and pickers are AshBackpex's; a `Ash.Type.Decimal`
  field with no `module` is drawn by `LagrangeWeb.Screen.Decimal`. A field
  the resource does not have fails compilation naming the screen and the
  field. An item action runs one Ash action through
  `LagrangeWeb.Screen.Action`. A screen over a tenant-scoped resource does
  not compile yet: the adapter passes no tenant.

  `LagrangeWeb.Shell.Router.lagrange_screens/1` mounts every screen at its
  `path` and lists it in the navigation under its `area`, by its
  `plural_name`. `live_view:` names a LiveView of the screen's own that the
  path draws instead of Backpex (`web-shell/FR-428`).
  """
  @moduledoc tier: :extension

  @type t :: %{
          module: module(),
          key: atom(),
          area: String.t(),
          path: String.t(),
          live_view: module() | nil
        }

  defmacro __using__(opts) do
    opts = Keyword.validate!(opts, [:key, :area, :path, :live_view])

    for key <- [:key, :area, :path], is_nil(opts[key]) do
      raise ArgumentError, "use LagrangeWeb.Screen needs #{key}:"
    end

    quote do
      use AshBackpex.LiveResource, extensions: [LagrangeWeb.Screen.Dsl]

      @doc false
      def __screen__ do
        %{
          module: __MODULE__,
          key: unquote(opts[:key]),
          area: unquote(opts[:area]),
          path: unquote(opts[:path]),
          live_view: unquote(opts[:live_view])
        }
      end
    end
  end
end
