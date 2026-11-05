defmodule LagrangeWeb.Screen.ActionsTest do
  @moduledoc "A screen's item action is drawn by the policy on the record and runs its Ash action (`web-shell/FR-426`)."
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import LagrangeWeb.Test.ScreenCase

  @endpoint LagrangeWeb.Test.ScreenEndpoint

  @archive ~s|[phx-value-action-key="archive"]|
  @delete ~s|[phx-value-action-key="delete"]|
  @defaults [
    show: %{module: Backpex.ItemActions.Show},
    edit: %{module: Backpex.ItemActions.Edit},
    delete: %{module: Backpex.ItemActions.Delete}
  ]

  setup do
    owner = person()
    %{owner: owner, stranger: person(), item: item(owner)}
  end

  @tag scenario: "web-shell/FR-426/S1"
  test "the card draws no archive control for an actor the policy refuses on the record",
       %{stranger: stranger, item: item} do
    {:ok, view, _html} = live(signed_in(stranger), "/catalog/items/#{item.id}/show")

    refute has_element?(view, @archive)
  end

  @tag subject: "LagrangeWeb.Screen.Action.run/3/asks-then-runs"
  test "archive asks first, then runs the archive action for the owner",
       %{owner: owner, item: item} do
    {:ok, view, _html} = live(signed_in(owner), "/catalog/items/#{item.id}/show")

    view |> element(@archive) |> render_click()
    assert has_element?(view, "#action-confirm-modal", "Archive this item?")
    refute Ash.get!(LagrangeWeb.Test.Catalog.Item, item.id, authorize?: false).archived

    view |> form("#action-confirm-modal form") |> render_submit()

    assert Ash.get!(LagrangeWeb.Test.Catalog.Item, item.id, authorize?: false).archived
  end

  @tag subject: "LagrangeWeb.Screen.Delete.handle/3/authorized"
  test "delete runs the destroy action as the actor, so a record the policy forbids stays",
       %{stranger: stranger, item: item} do
    delete = LagrangeWeb.Test.Screens.Items.item_actions(@defaults)[:delete].module

    socket = %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        flash: %{},
        current_user: stranger,
        live_resource: LagrangeWeb.Test.Screens.Items
      }
    }

    {:ok, socket} = delete.handle(socket, [item], %{})

    assert {:ok, _kept} = Ash.get(LagrangeWeb.Test.Catalog.Item, item.id, authorize?: false)
    assert socket.assigns.flash["error"]
  end

  @tag subject: "LagrangeWeb.Screen.Delete.handle/3/deletes"
  test "delete removes the owner's record through its destroy action",
       %{owner: owner, item: item} do
    {:ok, view, _html} = live(signed_in(owner), "/catalog/items/#{item.id}/show")
    press_delete(view)

    assert {:error, _not_found} =
             Ash.get(LagrangeWeb.Test.Catalog.Item, item.id, authorize?: false)
  end

  defp press_delete(view) do
    view |> element(@delete) |> render_click()
    view |> form("#action-confirm-modal form") |> render_submit()
  end

  @tag subject: "LagrangeWeb.Screen.Action.run/3/keyed-by-its-action"
  test "an item action keyed other than the Ash action it runs does not compile" do
    source = """
    defmodule LagrangeWeb.Test.Screens.Rekeyed do
      use LagrangeWeb.Screen, key: :rekeyed, area: "Catalog", path: "/catalog/rekeyed"

      backpex do
        resource LagrangeWeb.Test.Catalog.Item
        layout {LagrangeWeb.Test.ScreenLayout, :screen}

        fields do
          field :name
        end

        item_actions do
          action :retire, LagrangeWeb.Test.Screens.Items.Archive
        end
      end
    end
    """

    error = assert_raise Spark.Error.DslError, fn -> Code.compile_string(source) end
    assert Exception.message(error) =~ "LagrangeWeb.Test.Screens.Rekeyed"
    assert Exception.message(error) =~ ":archive"
  end
end
