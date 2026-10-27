defmodule LagrangeWeb.Shell.UI.ActionMenuTest do
  @moduledoc """
  What `LagrangeWeb.Shell.UI.ActionMenu` owes a reader before any script.

  The menu roles are in the server's response, because a static render -- this
  test, a crawler, a reader whose JS failed -- runs no script.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- an action menu states its menu roles before any script runs

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.UI.ActionMenu

  describe "action_menu/1" do
    @tag subject: "LagrangeWeb.Shell.UI.ActionMenu/icon-only-trigger-carries-name"
    test "the icon-only trigger carries the name it was given" do
      html = menu()

      assert html =~ ~s(aria-label="Session actions")
      assert html =~ ~s(title="Session actions")
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionMenu/trigger-says-opens-menu-which"
    test "the trigger says it opens a menu, and which one" do
      html = menu()
      document = LazyHTML.from_fragment(html)

      trigger = LazyHTML.query(document, "[data-part='trigger']")

      assert ["menu"] = LazyHTML.attribute(trigger, "aria-haspopup")
      assert ["false"] = LazyHTML.attribute(trigger, "aria-expanded")
      assert ["session-actions-menu"] = LazyHTML.attribute(trigger, "aria-controls")

      assert 1 == Enum.count(LazyHTML.query(document, "#session-actions-menu[role='menu']"))
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionMenu/trigger-button-rather-something-clickable"
    test "the trigger is a button rather than something clickable-looking" do
      assert menu() =~ ~s(<button)
    end
  end

  describe "action_menu_item/1" do
    # Items take focus from the menu's arrow keys (`menu_keys.js`), not
    # from Tab: the WAI-ARIA menu's roving focus.
    @tag subject: "LagrangeWeb.Shell.UI.ActionMenu/renders-menu-item-button-menus"
    test "renders as a menu item button that the menu's keys reach" do
      document = LazyHTML.from_fragment(menu())
      items = LazyHTML.query(document, "button[role='menuitem']")

      assert 2 == Enum.count(items)
      assert ["-1", "-1"] = LazyHTML.attribute(items, "tabindex")
      assert LazyHTML.text(items) =~ "Rename session"
      assert LazyHTML.text(items) =~ "Delete session"
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionMenu/disabled-item-not-tab-order"
    test "a disabled item is not in the tab order and says it is disabled" do
      html =
        render_component(&ActionMenu.action_menu_item/1, %{
          disabled: true,
          inner_block: slot("Delete session")
        })

      document = LazyHTML.from_fragment(html)
      item = LazyHTML.query(document, "[role='menuitem']")

      assert ["-1"] = LazyHTML.attribute(item, "tabindex")

      # A bare `data-disabled` for the styles, and the native `disabled`
      # that keeps it out of the menu's keys.
      assert html =~ "data-disabled"
      assert [_] = LazyHTML.attribute(item, "disabled")
    end
  end

  defp menu do
    assigns = %{}

    rendered_to_string(~H"""
    <ActionMenu.action_menu id="session-actions" label="Session actions">
      <ActionMenu.action_menu_item>Rename session</ActionMenu.action_menu_item>
      <ActionMenu.action_menu_item variant="destructive">
        Delete session
      </ActionMenu.action_menu_item>
    </ActionMenu.action_menu>
    """)
  end

  defp slot(text), do: [%{__slot__: :inner_block, inner_block: fn _, _ -> text end}]
end
