defmodule LagrangeWeb.Shell.UI.ProgressCircle do
  @moduledoc """
  Spectrum's ProgressCircle: a control-sized "this thing is working", where a
  bar does not fit.

  `value` draws the filled arc via `stroke-dasharray`; only the indeterminate
  case spins. The spin names its own duration rather than a `--ax-motion-*`
  role, since those are zeroed under `prefers-reduced-motion` and a stopped
  spinner reads as hung.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  A progress circle.

  ## Options

  * `:value` - 0-100; omit (or pass `indeterminate`) for a spinner
  * `:indeterminate` - spin rather than fill
  * `:label` - the accessible name; needed for a spinner, which has no other
    text
  * `:class` - additional classes

  ## Examples

      <.progress_circle indeterminate label="Starting the sandbox" />
      <.progress_circle value={62} label="Design progress" />
  """
  attr :value, :integer, default: nil
  attr :indeterminate, :boolean, default: false
  attr :label, :string, default: nil
  attr :class, :any, default: nil
  attr :rest, :global

  # A 32-unit box scaled by `size-progress-circle`, so density is CSS-only.
  @box 32
  @radius 14.0

  def progress_circle(assigns) do
    spinning = assigns.indeterminate or is_nil(assigns.value)
    value = assigns.value |> Kernel.||(0) |> max(0) |> min(100)
    circumference = 2 * :math.pi() * @radius

    assigns =
      assigns
      |> assign(:spinning, spinning)
      |> assign(:value, value)
      |> assign(:box, @box)
      |> assign(:radius, @radius)
      |> assign(:circumference, Float.round(circumference, 3))
      |> assign(:filled, Float.round(circumference * value / 100, 3))

    ~H"""
    <svg
      role="progressbar"
      aria-label={@label}
      aria-valuemin="0"
      aria-valuemax="100"
      aria-valuenow={if @spinning, do: nil, else: @value}
      data-part="progress-circle"
      data-indeterminate={to_string(@spinning)}
      viewBox={"0 0 #{@box} #{@box}"}
      fill="none"
      class={classes(["size-progress-circle shrink-0", @spinning && "ax-spin", @class])}
      {@rest}
    >
      <circle
        cx={@box / 2}
        cy={@box / 2}
        r={@radius}
        stroke="currentColor"
        stroke-width="var(--ax-part-progress-circle-stroke)"
        class="text-muted opacity-40"
      />
      <%!-- Rotated -90deg so the arc starts at twelve o'clock, not three. --%>
      <circle
        cx={@box / 2}
        cy={@box / 2}
        r={@radius}
        stroke="currentColor"
        stroke-width="var(--ax-part-progress-circle-stroke)"
        stroke-linecap="round"
        stroke-dasharray={
          if @spinning,
            do: "#{Float.round(@circumference * 0.25, 3)} #{@circumference}",
            else: "#{@filled} #{@circumference}"
        }
        transform={"rotate(-90 #{@box / 2} #{@box / 2})"}
        class="text-primary"
      />
    </svg>
    """
  end
end
