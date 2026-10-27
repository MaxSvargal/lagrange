defmodule LagrangeWeb.Shell.UI.InlineAlert do
  @moduledoc """
  Spectrum's **InlineAlert**: something the view needs to say, in place.

  ## Why this rather than a toast or a badge

  The three are answers to different questions, and the surface currently has
  only the third:

  | | where | who dismisses it | what it is about |
  |---|---|---|---|
  | Toast | over everything | itself, after a few seconds | something that just happened |
  | InlineAlert | in the flow, where the thing is | nobody -- it is part of the view | a condition that is still true |
  | Badge | on the thing | nobody | what the thing *is* |

  A refused sandbox, a stale poll, a design that stopped before finishing --
  all of these are *conditions that are still true*, and all of them are
  rendered today as a state indicator or as prose. An InlineAlert is what
  Spectrum uses to say them: a bordered region, a semantic tint, an icon, a
  heading and the sentence.

  ## The four roles, and why the tint is not the message

  `neutral`, `informative`, `positive`, `notice`, `negative` are Spectrum's
  semantic roles and each has a colour. The heading is required and the icon
  is `aria-hidden`: severity carried only by colour cannot be triaged by every
  reader.

  The tint is on the **border and the icon only**, never a filled ground. A
  filled negative panel is a high-attention element, and a view can have one of
  those; an alert is usually not the thing it should be spent on.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @roles ~w(neutral informative positive notice negative)

  @doc """
  An inline alert.

  ## Options

  * `:role_name` - one of #{inspect(@roles)}; `"neutral"` by default
  * `:heading` - the alert's first line; **required**
  * `:class` - additional classes

  ## Examples

      <.inline_alert role_name="negative" heading="The design stopped before finishing">
        The producer closed the stream after 4 KB without saying why.
      </.inline_alert>
  """
  attr :role_name, :string, values: @roles, default: "neutral"
  attr :heading, :string, required: true
  attr :class, :any, default: nil
  attr :rest, :global

  slot :inner_block, required: true

  def inline_alert(assigns) do
    assigns = assign(assigns, :tone, tone(assigns.role_name))

    ~H"""
    <div
      role="alert"
      data-part="inline-alert"
      data-alert-role={@role_name}
      class={
        classes([
          "flex items-start gap-ax-200 rounded-md border bg-background p-ax-200",
          @tone.border,
          @class
        ])
      }
      {@rest}
    >
      <%!-- `aria-hidden`, beside the words and never instead of them. The
            heading below is what carries the severity to a reader; this is a
            second channel for people who have it. --%>
      <.icon
        name={@tone.glyph}
        class={"size-4 shrink-0 mt-ax-25 " <> @tone.text}
      />
      <div class="flex min-w-0 flex-col gap-ax-75">
        <p data-part="alert-heading" class="text-sm font-bold">{@heading}</p>
        <div data-part="alert-body" class="text-body-sm text-muted-foreground">
          {render_slot(@inner_block)}
        </div>
      </div>
    </div>
    """
  end

  # One table, one decision per role. The border and the icon's colour are the
  # only two things a role changes -- there is deliberately no `bg-*` column,
  # because a filled alert is the emphasis this component is written to avoid
  # spending.
  defp tone("informative"),
    do: %{
      border: "border-informative",
      text: "text-on-informative",
      glyph: "lucide-info"
    }

  defp tone("positive"),
    do: %{border: "border-positive", text: "text-on-positive", glyph: "lucide-circle-check"}

  defp tone("notice"),
    do: %{border: "border-notice", text: "text-on-notice", glyph: "lucide-triangle-alert"}

  defp tone("negative"),
    do: %{
      border: "border-destructive",
      text: "text-on-destructive",
      glyph: "lucide-circle-alert"
    }

  defp tone(_),
    do: %{
      border: "border-border",
      text: "text-muted-foreground",
      glyph: "lucide-info"
    }
end
