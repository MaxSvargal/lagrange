defmodule LagrangeWeb.Shell.UI.Dialog do
  @moduledoc """
  A dialog: a native `<dialog>`, opened modal with `showModal()`.

  The browser does the work. A modal dialog sits in the top layer, makes
  the rest of the page inert (Tab and Shift+Tab stay inside it, a reader
  sees only it), closes on Escape, and returns focus to whatever opened it.
  `closedby="any"` also closes it on a click on its backdrop; where the
  browser has no `closedby`, `data-close-on-backdrop` is the fallback in
  `assets/js/ui/events.js`.

  ## Opening it

  * A `<button commandfor="<content id>" command="show-modal">`, before the
    socket connects too. `events.js` runs the same command where
    `commandfor` is not supported.
  * `JS.dispatch("lagrange:show-modal", to: "#<content id>")`, from anything
    that is not a button (a menu item, say).
  * `open={true}` on `dialog_content/1`: opened when it mounts.

  ## Closing it

  * The close button, Escape, or the backdrop.
  * `push_event(socket, "lagrange:close-dialog", %{id: "<content id>"})`.

  ## Component events

  * `:on-open` - Run when the dialog opens (`toggle`).
  * `:on-close` - Run when the dialog closes (`close`).
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component
  use Gettext, backend: LagrangeWeb.Gettext

  @doc """
  The dialog's root: a plain wrapper holding the opener and the content.

  ## Examples

      <.dialog id="profile">
        <.button commandfor="profile-content" command="show-modal">Edit</.button>
        <.dialog_content id="profile-content" aria-labelledby="profile-title">
          <.dialog_header>
            <.dialog_title id="profile-title">Edit profile</.dialog_title>
          </.dialog_header>
          ...
        </.dialog_content>
      </.dialog>
  """
  attr :id, :string, required: true
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def dialog(assigns) do
    ~H"""
    <div id={@id} data-component="dialog" data-part="root" class={@class} {@rest}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  attr :id, :string, default: nil, doc: "What an opener's `commandfor` names"
  attr :class, :string, default: nil
  attr :open, :boolean, default: false, doc: "Open (modal) as soon as it mounts"
  attr :"close-on-outside-click", :boolean, default: true

  attr :"on-open", :any,
    default: nil,
    doc: "An event name or a `Phoenix.LiveView.JS`, run when it opens"

  attr :"on-close", :any,
    default: nil,
    doc: "An event name or a `Phoenix.LiveView.JS`, run when it closes"

  attr :rest, :global
  slot :inner_block, required: true

  # ⚠️ `open` is never rendered: `<dialog open>` is non-modal. `open={true}`
  # dispatches `lagrange:show-modal` so `events.js` calls `showModal()`; then the
  # browser owns `open` and `keepReaderState` carries it through patches.
  #
  # ⚠️ **`open:grid`, never `grid`.** A display utility beats the user-agent
  # `dialog:not([open]) { display: none }`, and a closed dialog would render.
  #
  # The motion is the Studio preset, `.ax-enter`, on the token scale, so
  # reduced motion reaches it. There is no exit animation: a closed dialog
  # leaves the top layer at once.
  def dialog_content(assigns) do
    close_on_outside = assigns[:"close-on-outside-click"]

    assigns =
      assigns
      |> assign(:on_open, command(assigns[:"on-open"]))
      |> assign(:on_close, command(assigns[:"on-close"]))
      |> assign(:closedby, if(close_on_outside, do: "any", else: "closerequest"))
      |> assign(:close_on_backdrop, close_on_outside)
      |> assign(
        :mounted,
        if(assigns.open, do: Phoenix.LiveView.JS.dispatch("lagrange:show-modal"))
      )

    ~H"""
    <dialog
      id={@id}
      data-part="content"
      closedby={@closedby}
      data-close-on-backdrop={@close_on_backdrop}
      data-on-open={@on_open}
      data-on-close={@on_close}
      phx-mounted={@mounted}
      class={
        classes([
          "m-auto w-full max-w-lg gap-6 ax-hairline border-border-translucent bg-popover p-8 text-foreground shadow-floating-lg open:grid open:ax-enter backdrop:bg-scrim sm:rounded-lg",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}

      <%!-- `method="dialog"`: the browser closes the dialog it is in. No id,
            no script, and it works before the socket connects. --%>
      <form method="dialog" class="contents">
        <button
          type="submit"
          data-part="close-trigger"
          class="absolute right-5 top-5 rounded-xs opacity-70 transition-opacity hover:opacity-100 ax-focus"
        >
          <.icon name="lucide-x" class="size-4" />
          <span class="sr-only">{gettext("Close")}</span>
        </button>
      </form>
    </dialog>
    """
  end

  attr :class, :string, default: nil
  slot :inner_block, required: true

  def dialog_header(assigns) do
    ~H"""
    <div class={classes(["flex flex-col gap-2 text-center sm:text-left", @class])}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  attr :id, :string, default: nil, doc: "What the content's `aria-labelledby` names"
  attr :class, :string, default: nil
  slot :inner_block, required: true

  def dialog_title(assigns) do
    ~H"""
    <h3
      id={@id}
      data-part="title"
      class={classes(["text-lg font-semibold leading-tight tracking-tight", @class])}
    >
      {render_slot(@inner_block)}
    </h3>
    """
  end

  attr :id, :string, default: nil, doc: "What the content's `aria-describedby` names"
  attr :class, :string, default: nil
  slot :inner_block, required: true

  def dialog_description(assigns) do
    ~H"""
    <p id={@id} data-part="description" class={classes(["text-sm text-muted-foreground", @class])}>
      {render_slot(@inner_block)}
    </p>
    """
  end

  attr :class, :string, default: nil
  slot :inner_block, required: true

  def dialog_footer(assigns) do
    ~H"""
    <div class={classes(["flex flex-col-reverse sm:flex-row sm:justify-end sm:space-x-2", @class])}>
      {render_slot(@inner_block)}
    </div>
    """
  end
end
