defmodule LagrangeWeb.Shell.UI.SegmentedControl do
  @moduledoc """
  Spectrum's **SegmentedControl**: choosing which of several views to see.

  ## What it is for, and what it is not

  A SegmentedControl picks a **view of the same content** -- a zoom level, a
  layout, light or dark. It is not a form field (that is a RadioGroup, and it
  submits), and it is not a set of actions (that is an ActionGroup, and each
  member *does* something rather than *selects* something).

  The Studio surface improvises it today: the shell's top bar is five
  equal-weight outline pills that are actually a single choice, which is
  finding **K** and finding **L** at once -- five things asking to be noticed,
  where Spectrum draws one thing with one part of it selected.

  ## The selection indicator is a border, and it is 2px

  From `segmented-control-selection-border-width`, which is
  `{border-width-200}`. That matters more than it sounds: the temptation is to
  indicate selection with an accent fill, and a filled segment inside a bar is
  a high-attention element that the view almost certainly already spent
  elsewhere. Spectrum indicates it with a neutral track behind the selected
  segment and a border, and keeps the accent for the one thing the view wants
  pressed.

  ⚠️ Every segment is a `<button>` with `aria-checked` in a `radiogroup`, not
  a native radio: it drives a view held in assigns and must not submit.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  A segmented control.

  ## Options

  * `:value` - the selected segment's value
  * `:label` - the group's accessible name (required in practice)
  * `:on-select` - the `phx-click` event each segment fires; the segment's
    value arrives as `phx-value-segment`
  * `:part` - each segment's `data-part`, `"segment"` by default, so a surface
    can address its own segments
  * `:class` - additional classes

  ## Slots

  * `:segment` - one per choice, with `:value` and optional `:label`

  ## Examples

      <.segmented_control value={@density} label="Canvas density" on-select="set-density">
        <:segment value="fit">Fit</:segment>
        <:segment value="full">100%</:segment>
      </.segmented_control>
  """
  attr :value, :any, default: nil
  attr :label, :string, default: nil
  attr :"on-select", :string, default: nil
  attr :target, :any, default: nil, doc: "`phx-target` for `on-select`'s press."
  attr :part, :string, default: "segment"
  attr :class, :any, default: nil
  attr :rest, :global

  slot :segment, required: true do
    attr :value, :any, required: true
    attr :disabled, :boolean
  end

  def segmented_control(assigns) do
    ~H"""
    <div
      role="radiogroup"
      aria-label={@label}
      data-part="segmented-control"
      class={
        classes([
          "inline-flex items-center gap-ax-25 rounded-md bg-muted p-ax-25",
          @class
        ])
      }
      {@rest}
    >
      <button
        :for={segment <- @segment}
        type="button"
        role="radio"
        data-press
        data-part={@part}
        data-value={segment.value}
        aria-checked={to_string(segment.value == @value)}
        disabled={Map.get(segment, :disabled, false)}
        phx-click={assigns[:"on-select"]}
        phx-target={@target}
        phx-value-segment={segment.value}
        class={
          classes([
            "inline-flex shrink-0 items-center justify-center px-ax-200",
            "text-sm font-medium whitespace-nowrap",
            "ax-focus disabled:pointer-events-none disabled:opacity-50",
            # ⚠️ The unselected segment carries a *transparent* 2px border, not
            # no border. Without it the selected segment is 4px wider than its
            # neighbours and the whole bar shifts as the selection moves.
            "border-2 border-transparent",
            segment_classes(segment.value == @value)
          ])
        }
      >
        {render_slot(segment)}
      </button>
    </div>
    """
  end

  @segment_transition "transition-[color,background-color,border-color]"

  defp segment_classes(true),
    do:
      "h-control-100 rounded-sm border-border bg-background text-foreground #{@segment_transition}"

  defp segment_classes(false),
    do:
      "h-control-100 rounded-sm text-muted-foreground hover:text-foreground #{@segment_transition}"
end
