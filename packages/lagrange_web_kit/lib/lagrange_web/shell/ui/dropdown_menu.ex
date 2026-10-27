defmodule LagrangeWeb.Shell.UI.DropdownMenu do
  @moduledoc """
  A menu: `popover="auto"` content with `role="menu"`, opened by a
  `popovertarget` button, holding `role="menuitem"` buttons.

  The browser opens and closes it, before the socket connects too; a click
  outside and Escape close it (light dismiss). `ui/menu_keys.js` gives it
  the menu keyboard: opening focuses the first item, the arrow keys, Home,
  End and typeahead move focus between items, choosing an item closes the
  menu, and closing with focus inside returns focus to the trigger.
  `ui/events.js` writes the trigger's `aria-expanded` and the content's
  `data-state` on `beforetoggle`, and keeps both through patches. The
  content is placed like `LagrangeWeb.Shell.UI.Popover`'s.

  Anything that is not an item -- a label, a radiogroup, a plain link --
  stays out of the arrow keys and is reached with Tab.

  ## Example

      <.dropdown_menu id="user-menu">
        <.dropdown_menu_trigger for="user-menu-content">Open Menu</.dropdown_menu_trigger>
        <.dropdown_menu_content id="user-menu-content">
          <.dropdown_menu_label>My Account</.dropdown_menu_label>
          <.dropdown_menu_item on-select={JS.push("profile_selected")}>Profile</.dropdown_menu_item>
          <.dropdown_menu_separator />
          <.dropdown_menu_item variant="destructive" on-select="logout">Log out</.dropdown_menu_item>
        </.dropdown_menu_content>
      </.dropdown_menu>

  ## Component events

  * `:on-open` / `:on-close` on the content - Run when it opens or closes (`toggle`).
  * `:on-select` on an item - Run when it is chosen (its `phx-click`).
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @item_class "ax-row relative flex w-full cursor-default select-none items-center px-2 py-1.5 text-left text-sm ax-wash-hover data-[disabled]:pointer-events-none data-[disabled]:opacity-50"
  @destructive_class "text-on-destructive focus:bg-destructive/10 focus:text-on-destructive dark:focus:bg-destructive/20"

  @doc """
  The menu's root: a plain wrapper holding the trigger and the content.
  """
  attr :id, :string, required: true, doc: "Unique identifier for the dropdown menu"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def dropdown_menu(assigns) do
    ~H"""
    <div
      id={@id}
      class={classes(["relative inline-block", @class])}
      data-component="menu"
      data-part="root"
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  The button that opens and closes the menu named by `:for`, and its anchor.
  """
  attr :for, :string, required: true, doc: "The content's id"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def dropdown_menu_trigger(assigns) do
    ~H"""
    <button
      type="button"
      popovertarget={@for}
      aria-haspopup="menu"
      aria-expanded="false"
      aria-controls={@for}
      data-part="trigger"
      style={"anchor-name: --#{@for}"}
      class={classes([@class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  @doc """
  The menu the trigger opens.

  ## Options

  * `:id` - What the trigger's `:for` names.
  * `:side` - Where it sits against the trigger (top, right, bottom, left). Defaults to `"bottom"`.
  * `:align` - How it lines up with the trigger (start, center, end). Defaults to `"start"`.
  * `:side-offset` - The gap to the trigger, in pixels. Defaults to `4`.
  * `:on-open`, `:on-close` - An event name or a `Phoenix.LiveView.JS`.
  * `:sheet` - Below the column tier, open as a bottom sheet. Defaults to `true`.
  * `:class` - Additional CSS classes.
  """
  attr :id, :string, required: true
  attr :class, :string, default: nil
  attr :sheet, :boolean, default: true, doc: "A bottom sheet below the column tier"
  attr :side, :string, values: ~w(top right bottom left), default: "bottom"
  attr :align, :string, values: ~w(start center end), default: "start"
  attr :"side-offset", :integer, default: 4, doc: "Distance from the trigger in pixels"
  attr :"on-open", :any, default: nil, doc: "Run when the menu opens"
  attr :"on-close", :any, default: nil, doc: "Run when the menu closes"
  attr :rest, :global
  slot :inner_block, required: true

  # `min-width: anchor-size(width)` keeps the menu at least as wide as its
  # trigger where anchor positioning exists; elsewhere it is dropped.
  def dropdown_menu_content(assigns) do
    assigns =
      assigns
      |> assign(:on_open, command(assigns[:"on-open"]))
      |> assign(:on_close, command(assigns[:"on-close"]))
      |> assign(:offset, assigns[:"side-offset"])

    ~H"""
    <div
      id={@id}
      popover="auto"
      role="menu"
      tabindex="-1"
      data-part="content"
      data-anchored
      data-sheet={@sheet}
      data-side={@side}
      data-align={@align}
      data-state="closed"
      data-on-open={@on_open}
      data-on-close={@on_close}
      style={"position-anchor: --#{@id}; --ax-side-offset: #{@offset}px; min-width: anchor-size(width)"}
      class={
        classes([
          "z-50 min-w-[8rem] overflow-hidden rounded-md ax-hairline border-border-translucent bg-popover p-1 text-popover-foreground shadow-floating-md data-[state=open]:animate-in data-[state=open]:fade-in-0 data-[state=open]:zoom-in-95 data-[side=bottom]:slide-in-from-top-2 data-[side=left]:slide-in-from-right-2 data-[side=right]:slide-in-from-left-2 data-[side=top]:slide-in-from-bottom-2",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  A group of related items.
  """
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def dropdown_menu_group(assigns) do
    ~H"""
    <div data-part="group" role="group" class={classes([@class])} {@rest}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  A label for a section of the menu. Not an item: the arrow keys pass it.
  """
  attr :class, :string, default: nil
  attr :inset, :boolean, default: false
  attr :rest, :global
  slot :inner_block, required: true

  def dropdown_menu_label(assigns) do
    ~H"""
    <div
      data-part="label"
      class={classes(["px-2 py-1.5 text-sm font-bold", @inset && "pl-8", @class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  An item: a `role="menuitem"` button whose `:on-select` is its `phx-click`.

  ## Options

  * `:disabled` - Whether the item is disabled. Defaults to `false`.
  * `:variant` - Visual style variant of the item (default or destructive).
  * `:on-select` - An event name or a `Phoenix.LiveView.JS`, run when it is chosen.
  * `:class` - Additional CSS classes.
  """
  attr :class, :string, default: nil
  attr :value, :string, default: nil
  attr :variant, :string, values: ~w(default destructive), default: "default"
  attr :disabled, :boolean, default: false
  attr :"on-select", :any, default: nil, doc: "Run when the item is chosen"
  attr :rest, :global, include: ~w(commandfor command)
  slot :inner_block, required: true

  def dropdown_menu_item(assigns) do
    assigns =
      assigns
      |> assign(:on_select, command(assigns[:"on-select"]))
      |> assign(:item_class, @item_class)
      |> assign(:destructive_class, @destructive_class)

    ~H"""
    <button
      type="button"
      role="menuitem"
      tabindex="-1"
      data-part="item"
      data-value={@value}
      data-disabled={@disabled}
      disabled={@disabled}
      phx-click={@on_select}
      class={classes([@item_class, @variant == "destructive" && @destructive_class, @class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  @doc """
  An item that is a link.

  ## Options

  * `:disabled` - Whether the item is disabled. Defaults to `false`.
  * `:variant` - Visual style variant of the item (default or destructive).
  * `:class` - Additional CSS classes.
  """
  attr :class, :string, default: nil
  attr :value, :string, default: nil
  attr :variant, :string, values: ~w(default destructive), default: "default"
  attr :disabled, :boolean, default: false
  attr :rest, :global, include: ~w(href method navigate patch)
  slot :inner_block, required: true

  def dropdown_menu_link_item(assigns) do
    assigns =
      assigns
      |> assign(:item_class, @item_class)
      |> assign(:destructive_class, @destructive_class)

    ~H"""
    <.link
      role="menuitem"
      tabindex="-1"
      data-part="item"
      data-value={@value}
      data-disabled={@disabled}
      aria-disabled={@disabled && "true"}
      class={classes([@item_class, @variant == "destructive" && @destructive_class, @class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </.link>
    """
  end

  @doc """
  A separator between sections of the menu.
  """
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: false

  def dropdown_menu_separator(assigns) do
    ~H"""
    <div
      data-part="separator"
      role="separator"
      class={classes(["-mx-1 my-1 h-px bg-muted", @class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  A keyboard shortcut hint displayed in an item.
  """
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def dropdown_menu_shortcut(assigns) do
    ~H"""
    <span
      data-part="shortcut"
      class={classes(["ml-auto text-xs tracking-widest opacity-60", @class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </span>
    """
  end
end
