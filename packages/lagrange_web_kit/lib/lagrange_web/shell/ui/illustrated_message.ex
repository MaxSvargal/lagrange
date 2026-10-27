defmodule LagrangeWeb.Shell.UI.IllustratedMessage do
  @moduledoc """
  Spectrum's **IllustratedMessage**: a region with nothing in it, said properly.

  ## The failure this replaces

  An empty region and a region that failed to render look identical, and the
  Studio surface has several of both kinds of moment: a canvas with no
  variants on it, a rail with no conversations, a search with no matches. Each
  is currently a centred sentence, which answers "is anything here?" and
  neither of the two questions that follow it -- *why not*, and *what do I do*.

  Spectrum's answer has three parts and the third is the one usually left off:

    * an **illustration**, which is what makes the region read as deliberate
      rather than broken;
    * a **heading** saying what is absent;
    * a **body**, and optionally an **action** -- the way out.

  ⚠️ The illustration is `aria-hidden`. It carries nothing the heading does
  not, and an announced decorative graphic is noise in front of the sentence
  that matters.

  ## `title` at `heading` weight, not `heading` size

  Spectrum's own token decides it: `illustrated-message-large-title-font-size`
  resolves to `{title-size-xxl}`, the *title* scale rather than the *heading*
  one. An empty state is not a page heading -- it sits inside a region that
  already has one -- and setting it at heading size makes an absence the
  loudest thing on the view.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  An illustrated empty state.

  ## Options

  * `:heading` - what is absent; **required**
  * `:glyph` - a Lucide glyph name (`lucide-*`) for the illustration
  * `:class` - additional classes

  ## Slots

  * `:inner_block` - the body sentence
  * `:action` - the way out, usually a button

  ## Examples

      <.illustrated_message heading="No designs yet" glyph="lucide-sparkles">
        Describe what you want and the designer will draw it.
        <:action><.button phx-click="focus-composer">Start</.button></:action>
      </.illustrated_message>
  """
  attr :heading, :string, required: true
  attr :glyph, :string, default: "lucide-inbox"

  attr :size, :string,
    values: ~w(small medium large),
    default: "medium",
    doc: """
    Spectrum sizes this component's title by how much of the view it occupies:
    a message filling a whole region is `large`, one inside a card is `small`.
    """

  attr :heading_tag, :string,
    default: "p",
    doc: """
    ⚠️ A `<p>` by default and not an `<h2>`. An empty state is usually inside a
    region that already has a heading, and a second one there puts a phantom
    section in the document outline. Where the message IS the region -- the
    empty canvas -- the caller passes a heading level and takes on saying which.
    """

  attr :class, :any, default: nil
  attr :rest, :global

  slot :inner_block
  slot :action
  slot :illustration, doc: "Drawn in place of the glyph. The caller marks it `aria-hidden`."

  def illustrated_message(assigns) do
    ~H"""
    <div
      data-part="illustrated-message"
      class={
        classes([
          # `max-w-[380px]` is Spectrum's `illustrated-message-vertical-maximum-width`.
          # A measure rather than a width: the body is prose, and prose across a
          # 1440px canvas is unreadable however well it is centred.
          "mx-auto flex max-w-[380px] flex-col items-center gap-ax-200 p-ax-400 text-center",
          @class
        ])
      }
      {@rest}
    >
      <%!-- `text-muted-foreground` with no alpha modifier: `/60` renders a
              colour no token declares, and the subdued role is already
              Spectrum's illustration colour. --%>
      {render_slot(@illustration)}
      <span :if={@illustration == []} class="contents text-muted-foreground">
        <.icon
          name={@glyph}
          class={"shrink-0 " <> glyph_size(@size)}
        />
      </span>
      <.dynamic
        tag={@heading_tag}
        data-part="illustrated-heading"
        class={"font-bold " <> title_size(@size)}
      >
        {@heading}
      </.dynamic>
      <div
        :if={@inner_block != []}
        data-part="illustrated-body"
        class="text-body-sm text-muted-foreground"
      >
        {render_slot(@inner_block)}
      </div>
      <div :if={@action != []} data-part="illustrated-action" class="mt-ax-100">
        {render_slot(@action)}
      </div>
    </div>
    """
  end

  # The `title` scale, never the `heading` one. See the moduledoc: Spectrum's
  # own token for this resolves to `{title-size-xxl}`, and an absence set at
  # heading size is the loudest thing on the view.
  defp title_size("large"), do: "text-xl"
  defp title_size("small"), do: "text-sm"
  defp title_size(_), do: "text-base"

  defp glyph_size("large"), do: "size-12"
  defp glyph_size("small"), do: "size-6"
  defp glyph_size(_), do: "size-8"
end
