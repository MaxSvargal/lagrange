defmodule LagrangeWeb.Shell.UI.Badge do
  @moduledoc """
  Badge for short labels, statuses, or counts.

  ## Examples:

      <.badge>New</.badge>
      <.badge variant="secondary">Beta</.badge>
      <.badge variant="destructive">Error</.badge>
      <.badge variant="outline">Version 1.0</.badge>

      <div class="flex gap-2">
        <.badge>Default</.badge>
        <.badge variant="secondary">Secondary</.badge>
        <.badge variant="destructive">Destructive</.badge>
        <.badge variant="outline">Outline</.badge>
      </div>
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @variants %{
    "default" => "border-transparent bg-primary text-primary-foreground hover:bg-primary/80",
    "secondary" => "border-transparent bg-secondary text-secondary-foreground ax-wash-hover",
    "destructive" =>
      "border-transparent bg-destructive text-destructive-foreground hover:bg-destructive/80",
    "outline" => "text-foreground"
  }

  @doc """
  Renders a badge component.

  ## Options

  * `:class` - Additional CSS classes to apply to the badge.
  * `:variant` - The visual style of the badge. Available variants:
    * `"default"` - Primary color with white text (default)
    * `"secondary"` - Secondary color with contrasting text
    * `"destructive"` - Typically red, for warning or error states
    * `"outline"` - Bordered style with no background

  ## Examples

      <.badge>Badge</.badge>
      <.badge variant="destructive">Warning</.badge>
      <.badge variant="outline" class="text-sm">Custom</.badge>
  """
  attr :class, :any, default: nil

  # The tag is settable so a badge can be a `<span>` inside a sentence, where
  # a `<div>` would be invalid markup.
  attr :as, :string, default: "div"

  attr :variant, :string,
    values: Map.keys(@variants),
    default: "default",
    doc: "the badge variant style"

  attr :rest, :global
  slot :inner_block, required: true

  def badge(assigns) do
    assigns = assign(assigns, :variant_class, Map.fetch!(@variants, assigns.variant))

    ~H"""
    <.dynamic
      tag={@as}
      class={
        classes([
          # As in Spectrum, Badges are `rounded-sm` (4px) while Buttons are
          # pills, and a Badge is `font-medium`: it labels something else,
          # and 700 is the weight of the thing labelled.
          "inline-flex items-center rounded-sm border border-border px-ax-100 py-ax-50 text-xs font-medium transition-colors ax-focus",
          @variant_class,
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </.dynamic>
    """
  end
end
