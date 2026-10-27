defmodule LagrangeWeb.Shell.UI.Tabs do
  @moduledoc """
  Tabs from shadcn/ui on a pill track (`ax-tabs`), the selected tab a raised
  pill inside it.

  The roles, `aria-selected` and the roving `tabindex` are in the server's
  response. The colocated `.Tabs` hook adds the keyboard (arrows, Home, End,
  selection following focus), links tabs to panels, and shows the selected
  panel. Its listeners are delegated from the document, so the tabs work
  before the socket connects.

  A patch keeps the selection: the server's `value` wins only when the
  server changes it.

  ## Example:

      <.tabs id="settings" default="account" on-tab-changed="tab_changed">
        <.tabs_list>
          <.tabs_trigger value="account">Account</.tabs_trigger>
          <.tabs_trigger value="password">Password</.tabs_trigger>
        </.tabs_list>
        <.tabs_content value="account">Account settings go here</.tabs_content>
        <.tabs_content value="password">Password settings go here</.tabs_content>
      </.tabs>

  ## Component events

  * `:on-tab-changed` - the event pushed with `%{"value" => value}` when a
    different tab is selected. A trigger with its own `phx-click` pushes
    for itself: the hook presses it, arrow keys included.

  To change the selected tab from the server, update the `value` assign and
  let LiveView re-render.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  Primary tabs component that serves as a container for tab triggers and content.
  """
  attr :id, :string, required: true, doc: "Unique identifier for the tabs component"
  attr :default, :string, default: nil, doc: "Default selected tab value"
  attr :value, :string, default: nil, doc: "Currently selected tab value"
  attr :class, :string, default: nil
  attr :"on-tab-changed", :string, default: nil, doc: "Event pushed on a tab change"
  attr :rest, :global
  slot :inner_block, required: true

  def tabs(assigns) do
    ~H"""
    <div
      id={@id}
      class={classes(["", @class])}
      data-component="tabs"
      data-part="root"
      data-value={@value || @default}
      data-on-tab-changed={assigns[:"on-tab-changed"]}
      phx-hook=".Tabs"
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Tabs">
      // Delegated from the document when the bundle loads, so the tabs work
      // on the first render, before the socket connects; the hook re-applies
      // the selection after each patch. The keyboard presses the tab it
      // moves to, so a trigger's own `phx-click` runs for a key as for a pointer.
      const held = new WeakMap()
      const own = (root, sel) => [...root.querySelectorAll(sel)].filter((el) => el.closest("[data-component=tabs]") === root)
      const stateOf = (root) => {
        if (!held.has(root)) held.set(root, {server: root.dataset.value, current: root.dataset.value})
        const state = held.get(root)
        if (root.dataset.value !== state.server) state.server = state.current = root.dataset.value
        return state
      }
      function apply(root) {
        const state = stateOf(root), tabs = own(root, "[role=tab]")
        const on = tabs.find((t) => t.dataset.value === state.current && !t.disabled) || tabs.find((t) => !t.disabled)
        state.current = on?.dataset.value
        for (const tab of tabs) {
          tab.id ||= `${root.id}-trigger-${tab.dataset.value}`
          tab.setAttribute("aria-controls", `${root.id}-content-${tab.dataset.value}`)
          tab.setAttribute("aria-selected", String(tab === on))
          tab.dataset.state = tab === on ? "active" : "inactive"
          tab.tabIndex = tab === on ? 0 : -1
        }
        for (const thumb of own(root, "[data-part=thumb]")) place(thumb)
        for (const panel of own(root, "[role=tabpanel]")) {
          const tab = tabs.find((t) => t.dataset.value === panel.dataset.value)
          panel.id ||= `${root.id}-content-${panel.dataset.value}`
          if (tab) panel.setAttribute("aria-labelledby", tab.id)
          panel.dataset.state = panel.dataset.value === state.current ? "active" : "inactive"
          panel.hidden = panel.dataset.value !== state.current
        }
      }
      // The selected tab's ground is one thumb that slides between tabs. Until
      // it is placed once the selected tab draws its own, so the first paint
      // and a page without JavaScript are both marked.
      function place(thumb) {
        const on = thumb.parentElement.querySelector("[role=tab][aria-selected=true]")
        if (!on) return
        thumb.style.setProperty("--thumb-x", `${on.offsetLeft}px`)
        thumb.style.setProperty("--thumb-y", `${on.offsetTop}px`)
        thumb.style.setProperty("--thumb-w", `${on.offsetWidth}px`)
        thumb.style.setProperty("--thumb-h", `${on.offsetHeight}px`)
        if (!thumb.dataset.ready) {
          getComputedStyle(thumb).transform
          thumb.dataset.ready = "true"
        }
      }
      const hitOf = (event) => {
        const tab = event.target.closest?.("[role=tab]"), root = tab?.closest("[data-component=tabs]")
        return root ? {tab, root} : null
      }
      document.addEventListener("keydown", (event) => {
        const hit = hitOf(event)
        if (!hit) return
        const tabs = own(hit.root, "[role=tab]").filter((t) => !t.disabled), i = tabs.indexOf(hit.tab)
        const to = {ArrowRight: i + 1, ArrowLeft: i - 1, Home: 0, End: tabs.length - 1}[event.key]
        if (i < 0 || to === undefined) return
        event.preventDefault()
        const tab = tabs[(to + tabs.length) % tabs.length]
        tab.focus()
        tab.click()
      })
      document.addEventListener("click", (event) => {
        const hit = hitOf(event), state = hit && stateOf(hit.root)
        if (!hit || hit.tab.disabled || hit.tab.dataset.value === state.current) return
        state.current = hit.tab.dataset.value
        apply(hit.root)
        const name = hit.root.dataset.onTabChanged
        if (name && !hit.tab.hasAttribute("phx-click")) state.hook?.pushEvent(name, {value: state.current})
      })
      export default {
        mounted() {
          stateOf(this.el).hook = this
          const thumbs = own(this.el, "[data-part=thumb]")
          for (const thumb of thumbs) this.js().ignoreAttributes(thumb, ["style", "data-ready"])
          apply(this.el)
          this.resize = new ResizeObserver(() => thumbs.forEach(place))
          for (const thumb of thumbs) this.resize.observe(thumb.parentElement)
        },
        updated() { apply(this.el) },
        destroyed() { this.resize?.disconnect(); held.delete(this.el) }
      }
    </script>
    """
  end

  @doc """
  Container for tab triggers that provides proper styling and ARIA attributes.
  """
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def tabs_list(assigns) do
    ~H"""
    <div
      role="tablist"
      data-part="list"
      class={
        classes([
          "ax-tabs text-sm",
          @class
        ])
      }
      {@rest}
    >
      <span data-part="thumb" aria-hidden="true" class="ax-tabs-thumb"></span>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  Individual tab button that activates its corresponding content panel.
  """
  attr :value, :string, required: true, doc: "Unique value that identifies this tab"
  attr :class, :string, default: nil
  attr :disabled, :boolean, default: false

  # The server's rendering of the selection, so the first paint and a reload
  # already draw the underline and put the right tab in the Tab sequence
  # before the hook mounts.
  attr :selected, :boolean, default: false, doc: "Whether the server renders this tab selected"

  attr :href, :string,
    default: nil,
    doc: "An address the tab is a link to, so it works before and without the socket"

  attr :rest, :global
  slot :inner_block, required: true

  def tabs_trigger(%{href: href} = assigns) when is_binary(href) do
    ~H"""
    <a
      href={@href}
      role="tab"
      data-part="trigger"
      data-value={@value}
      data-state={if @selected, do: "active", else: "inactive"}
      aria-selected={to_string(@selected)}
      tabindex={if @selected, do: "0", else: "-1"}
      class={
        classes([
          "inline-flex items-center justify-center whitespace-nowrap",
          "text-sm font-normal ax-tabs-trigger ax-focus",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </a>
    """
  end

  def tabs_trigger(assigns) do
    ~H"""
    <button
      type="button"
      role="tab"
      data-part="trigger"
      data-value={@value}
      data-state={if @selected, do: "active", else: "inactive"}
      data-disabled={to_string(@disabled)}
      aria-selected={to_string(@selected)}
      tabindex={if @selected, do: "0", else: "-1"}
      class={
        classes([
          "inline-flex items-center justify-center whitespace-nowrap",
          "text-sm font-normal ax-tabs-trigger ax-focus",
          "disabled:pointer-events-none disabled:opacity-50",
          @class
        ])
      }
      disabled={@disabled}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  @doc """
  Content panel that corresponds to a tab trigger.
  """
  attr :value, :string, required: true, doc: "Value that matches a tab trigger"
  attr :class, :string, default: nil
  attr :selected, :boolean, default: false, doc: "Whether the server renders this panel shown"
  attr :rest, :global
  slot :inner_block, required: true

  def tabs_content(assigns) do
    ~H"""
    <div
      role="tabpanel"
      tabindex="0"
      data-part="content"
      data-value={@value}
      data-state={if @selected, do: "active", else: "inactive"}
      hidden={!@selected}
      class={
        classes([
          "mt-2 ax-focus",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end
end
