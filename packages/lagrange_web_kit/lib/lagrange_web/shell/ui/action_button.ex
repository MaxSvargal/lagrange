defmodule LagrangeWeb.Shell.UI.ActionButton do
  @moduledoc """
  Spectrum's **ActionButton**: an action that is not the view's answer.

  ## Why this is not `button variant="ghost"`

  `studio-spectrum-fidelity` finding **L**. The Studio surface improvises this
  component in three places -- the shell's top bar, the canvas's zoom toolbar,
  the awaiting region's row -- each time as a hand-rolled `<button>` with
  `inline-flex h-9 rounded-md border` written out again. Three copies of one
  idea come to disagree: one carries a border, one does not, and the third has
  a different height.

  It is also not the same component as `Button` wearing a quieter variant, and
  Spectrum is emphatic about the difference:

  | | Button | ActionButton |
  |---|---|---|
  | what it is | the view's action | *an* action, among several |
  | radius | pill | `sm` (4px) |
  | label weight | 700 | 500 |
  | resting fill | filled | none -- quiet by default |
  | how many per view | ideally one | as many as the toolbar needs |

  The weight and the radius are the tell. A pill at weight 700 reads as *the*
  thing to do; a 4px rectangle at weight 500 reads as a tool. A toolbar of
  eight pills is finding **K** -- eight things competing to be the one the eye
  lands on.

  ## Quiet, and what the alternative is for

  Quiet is the default and is what a toolbar wants. `emphasis="outlined"` adds
  a border for the case a toolbar sits on a surface its buttons would otherwise
  dissolve into -- an ActionButton over the canvas rather than in a bar.
  `emphasis="filled"` is Spectrum's non-quiet face, a neutral fill and no
  border: an action standing alone under text, where a quiet one would read
  as more text.

  ## Selection

  `selected` is a *state*, not a variant: an ActionGroup's members are toggles
  as often as actions. A selected member takes a neutral fill, not accent, so
  the view's one accent element stays unrivalled.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  An action button.

  ## Options

  * `:emphasis` - `"quiet"` (default), `"filled"` or `"outlined"`
  * `:shape` - `"rect"` (default, Spectrum's 4px corner) or `"pill"`
  * `:selected` - `true` or `false` in a toggle group, drawn as `aria-pressed`;
    `nil` (default) for a plain action
  * `:size` - `"default"` (32px) or `"sm"` (24px)
  * `:as` - the element to render; `"button"` unless a link is wanted
  * `:class` - additional classes
  * `:rest` - `disabled`, `phx-click`, `aria-label`, and so on

  ## Examples

      <.action_button phx-click="zoom-in" aria-label="Zoom in">
        <.icon name="lucide-plus" class="size-4" />
      </.action_button>

      <.action_button emphasis="outlined" selected={@view == :grid}>Grid</.action_button>
  """
  attr :as, :string, default: "button"
  attr :type, :string, default: nil
  attr :emphasis, :string, values: ~w(quiet filled outlined), default: "quiet"
  attr :shape, :string, values: ~w(rect pill), default: "rect"

  attr :selected, :boolean,
    default: nil,
    doc: "`nil` for a plain action; `true` or `false` makes it a toggle, with `aria-pressed`"

  attr :size, :string, values: ~w(default md sm), default: "default"
  attr :class, :any, default: nil
  attr :rest, :global, include: ~w(disabled form name value href navigate patch popovertarget)

  slot :inner_block, required: true

  def action_button(assigns) do
    ~H"""
    <.dynamic
      tag={@as}
      type={@type}
      data-press
      data-selected={@selected && "true"}
      aria-pressed={pressed(@selected)}
      class={
        classes([
          # ⚠️ `rounded-sm` and `font-medium`, and both are the point rather
          # than a smaller version of the Button's. See the moduledoc's table.
          "inline-flex shrink-0 items-center justify-center gap-ax-75 whitespace-nowrap",
          "text-sm font-medium",
          "ax-focus",
          "disabled:pointer-events-none disabled:opacity-50",
          shape_classes(@shape),
          size_classes(@size),
          emphasis_classes(@emphasis),
          # The resting hover is for unselected members only: a selected
          # member moves its own fill on hover, and a wash on top would
          # composite two answers into a different colour.
          !@selected && @shape != "pill" && hover_classes(@emphasis),
          # Selection last: it overrides the resting fill, and TwMerge resolves
          # a conflict in favour of what comes later. A pill member's thumb is
          # `ax-track-trigger`'s own, keyed on `aria-pressed`.
          @selected && @shape != "pill" && "bg-secondary text-secondary-foreground",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </.dynamic>
    """
  end

  # The corner is an attribute, not a caller's class, so it cannot drift per
  # call site. `pill` is only for a segmented group, where a 4px corner inside
  # a round track would read as a mistake.
  defp shape_classes("pill"), do: "ax-track-trigger"
  defp shape_classes(_), do: "rounded-sm transition-[color,background-color,border-color]"

  defp size_classes("sm"), do: "h-control-75 px-ax-100"
  defp size_classes("md"), do: "h-control-85 px-ax-100"
  defp size_classes(_), do: "h-control-100 px-ax-200"

  # `ax-wash-hover`, not `hover:bg-accent`: on the light theme `--color-accent`
  # matches every raised surface, so painting it shows nothing. A translucent
  # wash reads on every ground and leaves the label's contrast alone.
  defp hover_classes(_), do: "ax-wash-hover"

  defp emphasis_classes("outlined"), do: "border border-input bg-background"
  defp emphasis_classes("filled"), do: "bg-secondary text-secondary-foreground"

  defp emphasis_classes(_), do: nil

  defp pressed(nil), do: nil
  defp pressed(selected?), do: to_string(selected?)
end
