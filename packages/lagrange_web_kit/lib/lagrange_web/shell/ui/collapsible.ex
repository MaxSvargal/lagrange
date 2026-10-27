defmodule LagrangeWeb.Shell.UI.Collapsible do
  @moduledoc """
  A disclosure built on `<details>` and `<summary>`.

  The browser does the work: the summary is focusable, Enter and Space toggle
  it, and the content is hidden while closed, before the socket connects as
  well as after. `assets/js/ui/events.js` mirrors the open state onto the
  root's `data-state` and the summary's `aria-expanded`, the two attributes
  styles (`group-data-[state=open]:`) and tests have always read, and runs
  `on-open` / `on-close` from the native `toggle` event.

  ## Examples:

      <.collapsible id="collapsible-1" open>
        <.collapsible_trigger id="collapsible-1-trigger">
          Show content
        </.collapsible_trigger>
        <.collapsible_content id="collapsible-1-content">
          <p>Lorem ipsum dolor sit amet.</p>
        </.collapsible_content>
      </.collapsible>

  ⚠️ Trigger and content are DIRECT children of the root: a `<summary>` is the
  details' summary only as its child, so a wrapper between them keeps the
  disclosure shut. Put any wrapper outside the root.

  ⚠️ No button inside the trigger. A click on an interactive descendant of a
  `<summary>` activates that descendant and does not toggle; style the
  trigger itself (`button_variant/1`) instead.

  ## Component events

  * `:on-open` - Run when the collapsible opens.
  * `:on-close` - Run when the collapsible closes.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  The main collapsible component.

  ## Options

  * `:id` - Required unique identifier for the collapsible.
  * `:open` - Whether the collapsible is initially open. Defaults to `false`.
  * `:on-open` - An event name or a `Phoenix.LiveView.JS` command, run on open.
  * `:on-close` - The same, run on close.
  * `:class` - Additional CSS classes.
  """
  attr :id, :string, required: true, doc: "Unique identifier for the collapsible"
  attr :open, :boolean, default: false, doc: "Whether the collapsible is initially open"
  attr :"on-open", :any, default: nil, doc: "Handler for collapsible open event"
  attr :"on-close", :any, default: nil, doc: "Handler for collapsible close event"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def collapsible(assigns) do
    assigns =
      assigns
      |> assign(:on_open, command(assigns[:"on-open"]))
      |> assign(:on_close, command(assigns[:"on-close"]))

    # ⚠️ `open` is the server's for the first paint only; then the reader owns
    # it. `keepReaderState` (`assets/js/ui/events.js`) carries the live state
    # into every patch, the join included, which `phx-mounted` cannot guard.
    ~H"""
    <details
      id={@id}
      class={classes(["relative", @class])}
      data-component="collapsible"
      data-part="root"
      data-state={if(@open, do: "open", else: "closed")}
      data-on-open={@on_open}
      data-on-close={@on_close}
      open={@open}
      {@rest}
    >
      {render_slot(@inner_block)}
    </details>
    """
  end

  @doc """
  The trigger element that toggles the collapsible content.

  ## Options

  * `:id` - Required. Conventionally the root's id suffixed with `-trigger`.
  """
  attr :id, :string, required: true, doc: "Unique identifier for the trigger"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def collapsible_trigger(assigns) do
    ~H"""
    <summary
      id={@id}
      data-part="trigger"
      class={classes(["cursor-pointer list-none [&::-webkit-details-marker]:hidden", @class])}
      {@rest}
    >
      {render_slot(@inner_block)}
    </summary>
    """
  end

  @doc """
  The collapsible content that appears when triggered.

  ## Options

  * `:id` - Required. Conventionally the root's id suffixed with `-content`.
  """
  attr :id, :string, required: true, doc: "Unique identifier for the content region"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def collapsible_content(assigns) do
    ~H"""
    <div id={@id} data-part="content" class={classes([@class])} {@rest}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  # ⚠️ Both parts require an `id` for LiveView keying: without one a part is
  # rebuilt on patch, restarting animations and collapsing scroll containers.
  # The magic `data-phx-id` is pruned in shared-statics comprehensions.
  #
  # The open and close are animated in `app.css` ("Disclosures") on
  # `::details-content`, with `--duration-transition`, so
  # `prefers-reduced-motion: reduce` zeroes them with the rest of the scale.
end
