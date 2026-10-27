defmodule LagrangeWeb.Shell.UI.Button do
  @moduledoc """
  Button component with variants and sizes.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  # `ax-control` in `assets/css/app.css` draws the button face; each variant
  # is a modifier naming its `--ax-btn-*` tokens. `link` has no face.
  #
  # Every size states its own corner: labelled buttons are pills, icon-only
  # ones circles. `--_hit` widens a small control's hit area.
  #
  # A size is never a class at the call site: TwMerge 0.1.1 does not know
  # `h-control-*`, so an override adds a second height instead of replacing.
  @variants %{
    "default" => "ax-control ax-control-accent",
    "tint" => "ax-control ax-control-tint",
    "special" => "ax-control ax-control-special",
    "secondary" => "ax-control ax-control-neutral",
    "outline" => "ax-control ax-control-outline",
    "inverse" => "ax-control ax-control-inverse",
    "ghost" => "ax-control ax-control-ghost",
    "destructive" => "ax-control ax-control-destructive",
    "positive" => "ax-control ax-control-positive",
    "attention" => "ax-control ax-control-attention",
    "link" =>
      "text-on-primary underline-offset-4 hover:underline disabled:pointer-events-none disabled:opacity-50"
  }

  @sizes %{
    "xs" => "h-control-75 rounded-full px-ax-200 [--_hit:-10px]",
    "sm" => "h-control-85 rounded-full px-ax-200 [--_hit:-8px]",
    "default" => "h-control-100 rounded-full px-ax-150",
    "lg" => "h-control-150 rounded-full px-ax-400 [--_hit:-4px]",
    "icon-xs" => "size-control-75 rounded-full [--_hit:-10px]",
    "icon-sm" => "size-control-85 rounded-full [--_hit:-8px]",
    "icon" => "size-control-100 rounded-full",
    "icon-lg" => "size-control-200 rounded-full"
  }

  @doc """
  Renders a button with configurable styles and behaviors.

  ## Attributes

  * `:type` - HTML button type attribute (e.g., "button", "submit")
  * `:class` - Additional CSS classes
  * `:variant` - Visual style variant of the button:
      * `"default"` - Primary action button, on the accent
      * `"tint"` - Soft accent wash with an accent rim, for quiet suggestions
      * `"special"` - The one special action, on its own fill
      * `"secondary"` - Secondary action button
      * `"outline"` - Button with outline style
      * `"inverse"` - Button with the kit's face and no edge, filled with the
        surface's foreground: near-black in the light theme, near-white in the
        dark one
      * `"ghost"` - Button with minimal styling
      * `"destructive"`, `"positive"`, `"attention"` - Filled with that status
      * `"link"` - Button that appears as a link
  * `:size` - Size of the button:
      * `"xs"`, `"sm"`, `"default"`, `"lg"` - Labelled pills at the control
        steps 75, 85, 100 and 150 (24, 28, 32 and 36px on a desktop)
      * `"icon-xs"`, `"icon-sm"`, `"icon"` - Circles for an icon at the steps
        75, 85 and 100
      * `"icon-lg"` - Square button at the larger control step, for an icon
        button that is a pointer target rather than an adornment
  * `:rest` - Additional HTML attributes including `disabled`, `form`, `name`, `value`

  ## Examples

      <.button>Send</.button>
      <.button variant="destructive" phx-click="delete">Delete</.button>
      <.button variant="outline" size="sm">Cancel</.button>
      <.button variant="ghost" size="icon">
        <.icon name="lucide-x" />
      </.button>
      <.button type="submit" phx-disable-with="Saving...">Save Changes</.button>
  """
  attr :type, :string, default: nil
  attr :class, :any, default: nil

  attr :variant, :string,
    values: Map.keys(@variants),
    default: "default",
    doc: "the button variant style"

  attr :size, :string, values: Map.keys(@sizes), default: "default"

  attr :rest, :global, include: ~w(disabled form formnovalidate name value commandfor command)

  slot :inner_block, required: true

  def(button(assigns)) do
    assigns = assign(assigns, :variant_class, button_variant(assigns))

    ~H"""
    <button
      type={@type}
      data-press
      class={
        classes([
          "phx-submit-loading:opacity-75",
          @variant_class,
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  @doc "The sizes the size table draws."
  def sizes, do: Map.keys(@sizes)

  @doc """
  The classes of a button face, for a control that is not a `button/1` (a
  popover trigger, a link): `:variant` and `:size` as `button/1` takes them.
  """
  def button_variant(props \\ %{}) do
    variant = Map.get(props, :variant, "default")
    size = Map.get(props, :size, "default")

    "inline-flex items-center justify-center whitespace-nowrap text-sm font-normal ax-focus " <>
      "#{@sizes[size]} #{@variants[variant]}"
  end
end
