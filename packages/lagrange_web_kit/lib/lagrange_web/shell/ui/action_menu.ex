defmodule LagrangeWeb.Shell.UI.ActionMenu do
  @moduledoc """
  Spectrum's ActionMenu: one icon-only action opening a menu of actions.

  It composes `LagrangeWeb.Shell.UI.ActionButton` (the trigger) and
  `LagrangeWeb.Shell.UI.DropdownMenu` (the native popover menu); this
  module adds only the composition and the ARIA. The roles are in the
  server's response, so a static render reads the same menu a browser does.

  Items only, no form fields: arrow keys move between items. An action that
  needs typing opens a `LagrangeWeb.Shell.UI.Dialog` from a menu item.

  `label` is required: the trigger has no text, and the label is both its
  accessible name and its tooltip.

  ## Examples

      <.action_menu id="session-actions" label="Session actions">
        <.action_menu_item on-select={JS.exec("data-show", to: "#new-session")}>
          New session
        </.action_menu_item>
        <.action_menu_item variant="destructive" on-select={JS.push("delete_conversation")}>
          Delete session
        </.action_menu_item>
      </.action_menu>
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  alias LagrangeWeb.Shell.UI.ActionButton
  alias LagrangeWeb.Shell.UI.DropdownMenu

  @doc """
  The menu and the button that opens it.

  ## Options

  * `:id` - required; the trigger's `aria-controls` is derived from it
  * `:label` - required; the trigger's accessible name and its `title`
  * `:icon` - the trigger's glyph. Defaults to Spectrum's "More" affordance
  * `:size` - passed to the trigger's `ActionButton`
  * `:emphasis` - passed to the trigger's `ActionButton`
  * `:align` / `:side` - where the menu opens relative to the trigger
  * `:class` - additional classes on the root
  """
  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :icon, :string, default: "lucide-ellipsis-vertical"
  attr :size, :string, values: ~w(default sm), default: "default"
  attr :emphasis, :string, values: ~w(quiet outlined), default: "quiet"
  attr :align, :string, values: ~w(start center end), default: "end"
  attr :side, :string, values: ~w(top right bottom left), default: "bottom"
  attr :class, :any, default: nil
  attr :rest, :global

  slot :inner_block, required: true

  def action_menu(assigns) do
    ~H"""
    <DropdownMenu.dropdown_menu id={@id} class={@class} {@rest}>
      <%!-- `ActionButton` directly, to keep `emphasis` and `size`; it carries
            the `popovertarget` and anchor `dropdown_menu_trigger/1` would. --%>
      <ActionButton.action_button
        data-part="trigger"
        type="button"
        size={@size}
        emphasis={@emphasis}
        title={@label}
        aria-label={@label}
        aria-haspopup="menu"
        aria-expanded="false"
        aria-controls={"#{@id}-menu"}
        popovertarget={"#{@id}-menu"}
        style={"anchor-name: --#{@id}-menu"}
      >
        <.icon name={@icon} class="size-4" />
      </ActionButton.action_button>
      <DropdownMenu.dropdown_menu_content
        id={"#{@id}-menu"}
        side={@side}
        align={@align}
        aria-label={@label}
      >
        {render_slot(@inner_block)}
      </DropdownMenu.dropdown_menu_content>
    </DropdownMenu.dropdown_menu>
    """
  end

  @doc """
  One action in the menu.

  Everything `LagrangeWeb.Shell.UI.DropdownMenu.dropdown_menu_item/1` takes:
  a `role="menuitem"` button, which can open a dialog with `commandfor`.

  ## Options

  * `:variant` - `"default"` or `"destructive"`
  * `:disabled` - whether the action is unavailable
  * `:on-select` - what selecting it does
  * `:class` - additional classes
  """
  attr :variant, :string, values: ~w(default destructive), default: "default"
  attr :disabled, :boolean, default: false
  attr :"on-select", :any, default: nil
  attr :class, :any, default: nil
  attr :rest, :global, include: ~w(commandfor command)

  slot :inner_block, required: true

  def action_menu_item(assigns) do
    ~H"""
    <DropdownMenu.dropdown_menu_item
      variant={@variant}
      disabled={@disabled}
      on-select={assigns[:"on-select"]}
      class={classes(["w-full gap-ax-100 px-ax-100 py-ax-75 text-left", @class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </DropdownMenu.dropdown_menu_item>
    """
  end

  @doc """
  A rule between two runs of actions.
  """
  attr :class, :any, default: nil
  attr :rest, :global

  def action_menu_separator(assigns) do
    ~H"""
    <DropdownMenu.dropdown_menu_separator class={@class} {@rest} />
    """
  end
end
