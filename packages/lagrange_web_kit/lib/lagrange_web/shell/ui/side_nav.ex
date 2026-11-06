defmodule LagrangeWeb.Shell.UI.SideNav do
  @moduledoc """
  Spectrum's **SideNav**: a two-level navigation list with one current entry.

  ## Why this is not shadcn's sidebar

  Shadcn's **page-level** sidebar parts
  (`sidebar_menu`, `sidebar_menu_item`, `sidebar_menu_button` and their `sub`
  variants) carry, along with the list, what this component must not have:

    * a `data-state` collapse vocabulary (`expanded`/`collapsed`), which the
      rail's own `<aside>` already uses for a different fact;
    * the `peer`/`group` coupling between the panel and its trigger;
    * the sidebar's own geometry -- `hidden md:block` on the root and
      `fixed inset-y-0` on the panel -- which would delete the rail below 768px.

  A SideNav is the list and nothing else: a `<nav>`, groups, entries, and
  `aria-current` on the one that is open. Reusing the sidebar parts would mean
  adopting their attribute vocabulary inside a region whose parent already
  spends it, which is how two meanings end up on one attribute.

  ## The structure is nested lists, and that is the accessible part

  A group is a `<li>` holding a heading and its own `<ul>`, and that inner list
  is `aria-labelledby` the heading. That is what lets a screen reader say
  *"Marketing site, list, 4 items"* rather than reading eleven entries as one
  flat run with the project names smuggled in as items. It is also why
  `side_nav_group/1` requires an `id`: the heading has to be nameable.

  `aria-current="page"` belongs on exactly one entry. `current?` is the
  entry's own attribute because only the caller knows what "current" means; a
  list with two current entries is a caller bug this cannot detect.

  ## Selection is a `<button>` by default

  `as` exists for the caller that wants a link, but the default is a button
  posting `phx-click`: a `<.link patch>` locks the control that triggered it
  until `handle_params/3` comes back.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  The navigation landmark holding the groups.

  ## Options

  * `:label` - the landmark's accessible name. Required in practice: a page
    with more than one `<nav>` announces them by name, and an unnamed one is
    "navigation" twice.
  * `:class` - additional classes

  ## Examples

      <.side_nav label="Sessions">
        <.side_nav_group id="p-1" label="Marketing site">
          <.side_nav_item current?={true} phx-click="select">Homepage copy</.side_nav_item>
        </.side_nav_group>
      </.side_nav>
  """
  attr :label, :string, default: nil
  attr :id, :string, default: nil
  attr :part, :string, default: "side-nav", doc: "The `data-part` name. See `side_nav_item/1`'s."

  attr :mark, :boolean,
    default: false,
    doc: "Draws the one element a hook places under the current entry. Needs an `id`."

  attr :class, :any, default: nil
  attr :rest, :global

  slot :inner_block, required: true

  slot :empty,
    doc: """
    What the navigation renders when it holds no groups at all. It sits beside
    the list rather than inside it, because a `<p>` is not a permitted child of
    a `<ul>`.
    """

  def side_nav(assigns) do
    ~H"""
    <nav
      id={@id}
      aria-label={@label}
      data-part={@part}
      class={classes(["min-w-0", @class])}
      {@rest}
    >
      <span
        :if={@mark}
        id={@id && "#{@id}-mark"}
        data-part="side-nav-mark"
        aria-hidden="true"
        phx-update="ignore"
      />
      <ul class="flex min-w-0 flex-col gap-ax-200 p-ax-100">
        {render_slot(@inner_block)}
      </ul>
      {render_slot(@empty)}
    </nav>
    """
  end

  @doc """
  One group of entries, under its own heading.

  ## Options

  * `:id` - required; the heading's id is derived from it and the group's list
    is labelled by that heading
  * `:label` - the heading's text
  * `:class` - additional classes
  * `:rest` - the caller's own hooks, on the group element

  The `empty` slot is what a group with no entries renders. A group that
  rendered nothing at all would be indistinguishable from a group that failed
  to render, which is the same rule `LagrangeWeb.Shell.State` states
  about an empty region.
  """
  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :current?, :boolean, default: false
  attr :part, :string, default: "side-nav-group", doc: "The `data-part` name."
  attr :class, :any, default: nil
  attr :label_class, :any, default: nil, doc: "Classes for the heading, not for the group."
  attr :rest, :global

  slot :inner_block, required: true

  slot :heading,
    doc: """
    What the heading holds, when the group's name is itself a control. The
    element carrying the id stays a `<span>` either way, so the inner list is
    labelled by the same node whether the caller made it actionable or not --
    `aria-labelledby` naming a node that comes and goes is worse than a heading
    that is only text.
    """

  slot :empty

  def side_nav_group(assigns) do
    ~H"""
    <li
      id={@id}
      data-part={@part}
      data-current={to_string(@current?)}
      class={classes(["flex min-w-0 flex-col", @class])}
      {@rest}
    >
      <span
        id={"#{@id}-label"}
        data-part="side-nav-group-label"
        class={classes(["min-w-0 text-sm text-foreground", @label_class])}
      >
        <%= if @heading == [] do %>
          <span class="block truncate px-ax-100 py-ax-85">{@label}</span>
        <% else %>
          {render_slot(@heading)}
        <% end %>
      </span>
      <ul aria-labelledby={"#{@id}-label"} class="flex min-w-0 flex-col gap-ax-25">
        {render_slot(@inner_block)}
      </ul>
      {render_slot(@empty)}
    </li>
    """
  end

  @doc """
  One entry.

  ## Options

  * `:current?` - whether this entry is the one being viewed; renders
    `aria-current="page"` and the selected treatment
  * `:as` - the element to render; `"button"` unless a link is wanted
  * `:class` - additional classes
  * `:rest` - `phx-click`, `phx-value-*`, `data-*`, `href`, and so on

  The `trailing` slot sits at the end of the row, after the label, and does not
  shrink. It is where a status indicator goes: beside the title as an element
  rather than concatenated into it.
  """
  attr :current?, :boolean, default: false
  attr :as, :string, default: "button"

  # ⚠️ `"button"` and not `nil`. A bare `<button>` inside a form is a submit
  # button, and a navigation entry that submits the form it happens to sit in
  # is a defect that only shows up once someone puts one there.
  attr :type, :string, default: "button"

  # An attribute, not `:global`: a `data-part` in `@rest` would render a second
  # one, and the browser keeps the first, so the override would silently lose.
  attr :part, :string, default: "side-nav-item"
  attr :icon, :string, default: nil, doc: "A `lucide-<name>` glyph before the label."
  attr :class, :any, default: nil
  attr :row, :map, default: %{}, doc: "Attributes for the entry's `<li>`, not its button."
  attr :rest, :global, include: ~w(disabled href navigate patch)

  slot :inner_block, required: true
  slot :trailing

  slot :action,
    doc: """
    A control that acts ON the entry rather than opening it -- a pin, say. It
    is drawn beside the entry's own button and never inside it, because a
    `<button>` inside a `<button>` is invalid markup a browser silently
    re-parents. It overlays the row's end edge and appears on hover or focus;
    a caller that wants it standing (a pinned entry's pin) says so on its own
    classes with `data-[standing=true]:opacity-100`.
    """

  def side_nav_item(assigns) do
    ~H"""
    <li class="group/side-nav-item relative min-w-0" {@row}>
      <.dynamic
        tag={@as}
        type={@as == "button" && @type}
        data-part={@part}
        data-current={to_string(@current?)}
        aria-current={@current? && "page"}
        class={
          classes([
            "ax-row flex w-full min-w-0 items-center px-ax-100 py-ax-85 text-left text-sm",
            if(@icon, do: "gap-ax-100", else: "gap-ax-75"),
            "text-foreground-secondary hover:text-foreground",
            "ax-transition ax-focus",
            @class
          ])
        }
        {@rest}
      >
        <.icon
          :if={@icon}
          name={@icon}
          class="size-4.5 shrink-0 text-foreground-tertiary group-hover/side-nav-item:text-foreground-secondary"
        />
        <span class="min-w-0 flex-1 truncate">{render_slot(@inner_block)}</span>
        <span :if={@trailing != []} class="flex shrink-0 items-center">
          {render_slot(@trailing)}
        </span>
      </.dynamic>
      <span
        :if={@action != []}
        data-part="side-nav-item-action"
        class="absolute inset-y-0 end-ax-50 flex items-center"
      >
        {render_slot(@action)}
      </span>
    </li>
    """
  end

  @doc """
  The product's screens (`web-shell/FR-427`): one group per `area`, in the
  order the areas first appear, and one link per screen, by its title.

  * `:screens` - the router's `__screens__/0`
  * `:current_path` - the path being viewed; the screen at or above it is current
  """
  attr :screens, :list, required: true
  attr :current_path, :string, default: nil
  attr :label, :string, default: "Screens"
  attr :rest, :global

  def screen_nav(assigns) do
    screens = assigns.screens

    areas =
      for area <- screens |> Enum.map(& &1.area) |> Enum.uniq(),
          do: {area, Enum.filter(screens, &(&1.area == area))}

    assigns = assign(assigns, :areas, areas)

    ~H"""
    <.side_nav label={@label} part="screen-nav" {@rest}>
      <.side_nav_group :for={{area, screens} <- @areas} id={"screens-#{slug(area)}"} label={area}>
        <.side_nav_item
          :for={screen <- screens}
          as="a"
          href={screen.path}
          current?={current?(screen.path, @current_path)}
        >
          {screen.title}
        </.side_nav_item>
      </.side_nav_group>
    </.side_nav>
    """
  end

  defp slug(area), do: area |> String.downcase() |> String.replace(~r/[^a-z0-9]+/u, "-")

  defp current?(_path, nil), do: false
  defp current?(path, current), do: current == path or String.starts_with?(current, path <> "/")
end
