defmodule LagrangeWeb.Shell.CoreComponents do
  @moduledoc """
  Provides core UI components.

  These are the application-level components every surface shares: `flash/1`
  and `icon/1`, plus `translate_error/1` and `translate_errors/2`. Buttons and
  fields come from `LagrangeWeb.Shell.UI` (`Button`, `Input`, `Form`) and
  nowhere else. The generator's `header/1`, `table/1` and `list/1` had no caller
  and were removed; `LagrangeWeb.Shell.UI.Table`
  is the table the Studio uses.

  ## Where the styling comes from (016 FR-005)

  Two layers, and the split is not negotiable per screen:

    * **The token sheet** (`assets/css/tokens/theme.css`) governs colour,
      contrast, focus treatment, corner radius, elevation and type scale. It
      reaches this module as the shadcn role
      names bridged in `assets/css/app.css` -- `bg-background`,
      `text-muted-foreground`, `border-input`, `ring-ring`. Every one of those
      resolves to an `--ax-*` role and to nothing else.

    * **The kit** (`LagrangeWeb.Shell.UI`, owned here and built on native
      elements) governs arrangement, density and choreography.
      Where its API fits, this module delegates rather than restating; where it
      does not -- the flash is a LiveView-positioned toast with dismissal
      semantics no library component has -- the markup is written here against
      the same role vocabulary.

  A colour literal anywhere in this file would be a defect, not a shortcut.

  References:

    * `LagrangeWeb.Shell.UI` - the vendored component set, and its
      module doc for the precedence rule above in full.

    * [Tailwind CSS](https://tailwindcss.com) - layout, sizing, flexbox, grid
      and spacing. Its spacing utilities are Tailwind's linear ramp, not
      `--ax-space-*` (see `app.css` for why).

    * [Lucide](https://lucide.dev) - see `icon/1` for usage.

    * [Phoenix.Component](https://hexdocs.pm/phoenix_live_view/Phoenix.Component.html) -
      the component system used by Phoenix. Some components, such as `<.link>`
      and `<.form>`, are defined there.
  """
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  require Logger

  alias Phoenix.LiveView.JS

  @doc """
  Renders a flash message as a toast.

  The toast is a solid bar: an icon naming the kind, the message, and a close
  button. `:info` is the `neutral` variant (an inverted surface), `:error` is
  the `negative` one. The kind is never written out as a visible word -- the
  icon carries it for sight, `role` (`status` / `alert`) and a visually hidden
  label carry it for a screen reader, so `studio/FR-162`'s "not by colour alone"
  still holds.

  Positioning is not this component's job: `LagrangeWeb.Layouts.flash_group/1`
  and the Studio shell each own a toast region, and the auth layout renders
  the same toast in the card column.

  ## Dismissal

    * the close button hides the toast and clears the flash key on the server,
      so the message does not come back on the next render;
    * an `:info` toast dismisses itself after `timeout` ms (default 5000, S2's
      minimum). The timer pauses while the pointer is over the toast or focus
      is inside it, so it never disappears under someone reading it;
    * an `:error` toast stays until closed: S2 does not auto-dismiss a toast
      that asks for attention.

  ## Examples

      <.flash kind={:info} flash={@flash} />
      <.flash
        id="welcome-back"
        kind={:info}
        phx-mounted={show("#welcome-back") |> JS.remove_attribute("hidden")}
        hidden
      >
        Welcome Back!
      </.flash>
  """
  attr :id, :string, doc: "the optional id of flash container"
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :error], doc: "used for styling and flash lookup"

  attr :timeout, :any,
    doc: "ms before the toast dismisses itself, or `nil` to stay; defaults by kind"

  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"

  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    assigns =
      assigns
      |> assign_new(:id, fn -> "flash-#{assigns.kind}" end)
      |> assign_new(:timeout, fn -> default_timeout(assigns.kind) end)

    # A toast with its own slot content is not a flash entry (the connection
    # toasts in `flash_group/1`), so closing it must not clear a real flash
    # of the same kind.
    assigns =
      assign(
        assigns,
        :dismiss,
        dismiss_flash(assigns.id, assigns.kind, assigns.inner_block == [])
      )

    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@id}
      role={if @kind == :error, do: "alert", else: "status"}
      data-kind={@kind}
      data-timeout={@timeout}
      data-dismiss={@dismiss}
      phx-hook=".FlashTimeout"
      class={[
        "pointer-events-auto flex w-full items-start gap-ax-100 rounded-lg py-ax-75 ps-ax-300 pe-ax-75",
        "text-sm shadow-floating animate-in fade-in-0 slide-in-from-bottom-2",
        @kind == :info && "bg-foreground text-background",
        @kind == :error && "bg-destructive text-destructive-foreground"
      ]}
      {@rest}
    >
      <.icon :if={@kind == :info} name="lucide-info" class="mt-ax-85 size-5 shrink-0" />
      <.icon :if={@kind == :error} name="lucide-triangle-alert" class="mt-ax-85 size-5 shrink-0" />
      <div class="min-w-0 flex-1 py-ax-85">
        <span class="sr-only">{kind_label(@kind)}:</span>
        <p :if={@title} class="font-bold">{@title}</p>
        <p class="whitespace-pre-line break-words">{msg}</p>
      </div>
      <button
        type="button"
        phx-click={@dismiss}
        class="grid size-8 shrink-0 cursor-pointer place-items-center rounded-full transition-colors hover:bg-current/10 active:bg-current/20 ax-focus"
        aria-label={gettext("Close")}
      >
        <.icon name="lucide-x" class="size-4" />
      </button>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".FlashTimeout">
      import hook from "@/js/core/flash_timeout.js";
      export default hook;
    </script>
    """
  end

  defp default_timeout(:info), do: 5000
  defp default_timeout(:error), do: nil

  defp kind_label(:info), do: gettext("Notification")
  defp kind_label(:error), do: gettext("Error")

  # Hide first, then clear: the hide is client-side and works on a controller
  # rendered page too, where there is no LiveView to receive the push.
  defp dismiss_flash(id, kind, clear_flash?) do
    js =
      JS.hide(
        to: "##{id}",
        time: 130,
        transition: {"animate-out fade-out-0 slide-out-to-bottom-2", "", ""}
      )

    if clear_flash?, do: JS.push(js, "lv:clear-flash", value: %{key: kind}), else: js
  end

  @glyph_dir Map.fetch!(Mix.Project.deps_paths(), :lucide)
  @external_resource @glyph_dir
  @filled ~w(user square pin)
  @glyphs (for file <- File.ls!(@glyph_dir), Path.extname(file) == ".svg", into: MapSet.new() do
             Path.basename(file, ".svg")
           end)
          |> MapSet.union(MapSet.new(@filled, &(&1 <> "-filled")))
  @refuse_unknown_glyph Mix.env() in [:dev, :test]

  @doc """
  Renders a [Lucide](https://lucide.dev) glyph as a `lucide-<name>` mask,
  drawn in `currentColor` at 18px. A `size-*` class resizes it; its colour
  comes from the text around it, so set colour on the container
  (`studio/FR-264/S3` measures the glyph against its parent's colour).

  The glyph is `aria-hidden` by default: a labelled control names itself,
  and an icon-only control carries its own `aria-label`.

  A name outside the pinned set raises in dev and test. In prod it renders an
  empty span and logs, so a missing glyph never takes the page down.

  ## Examples

      <.icon name="lucide-x" />
      <.icon name="lucide-loader-circle" class="ml-1 size-3 motion-safe:animate-spin" />
  """
  attr :name, :string, required: true
  attr :class, :any, default: ""
  attr :rest, :global, default: %{"aria-hidden": "true"}

  def icon(%{name: "lucide-" <> glyph} = assigns) do
    if MapSet.member?(@glyphs, glyph), do: glyph_span(assigns), else: unknown_glyph(assigns)
  end

  def icon(assigns), do: unknown_glyph(assigns)

  defp glyph_span(assigns) do
    ~H"""
    <span class={[@name, @class]} {@rest} />
    """
  end

  @doc false
  def filled_glyphs, do: @filled

  defp unknown_glyph(%{name: name} = assigns) do
    message = unknown_glyph_message(name)
    if @refuse_unknown_glyph, do: raise(ArgumentError, message)

    Logger.warning(message)

    ~H"""
    <span class={@class} {@rest} />
    """
  end

  defp unknown_glyph_message("hero-" <> _ = name),
    do:
      "icon/1: #{inspect(name)} is a Heroicons name; icon/1 draws Lucide glyphs, named \"lucide-<name>\""

  defp unknown_glyph_message(name),
    do: "icon/1: #{inspect(name)} is not a glyph in deps/lucide/icons"

  ## JS Commands

  def show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      time: 300,
      transition:
        {"transition-all ease-out duration-300",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95",
         "opacity-100 translate-y-0 sm:scale-100"}
    )
  end

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"transition-all ease-in duration-200", "opacity-100 translate-y-0 sm:scale-100",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95"}
    )
  end

  @doc """
  Translates an error message using gettext.
  """
  def translate_error({msg, opts}) do
    # When using gettext, we typically pass the strings we want
    # to translate as a static argument:
    #
    # # Translate the number of files with plural rules
    # dngettext("errors", "1 file", "%{count} files", count)
    #
    # However the error messages in our forms and APIs are generated
    # dynamically, so we need to translate them by calling Gettext
    # with our gettext backend as first argument. Translations are
    # available in the errors.po file (as we use the "errors" domain).
    if count = opts[:count] do
      Gettext.dngettext(LagrangeWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(LagrangeWeb.Gettext, "errors", msg, opts)
    end
  end

  @doc """
  Translates the errors for a field from a keyword list of errors.
  """
  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end
end
