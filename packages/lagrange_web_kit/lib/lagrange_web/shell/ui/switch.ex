defmodule LagrangeWeb.Shell.UI.Switch do
  @moduledoc """
  A switch: a native `<input type="checkbox" role="switch">`.

  The browser handles focus, toggling and the checked state, before the
  socket connects too. The input is the track; the handle is a sibling that
  follows it with `peer-checked:`. Global attributes (`id`, `aria-label`,
  `phx-click`) land on the input, so a label's `for` reaches the control.

  ## Component events

  * `:on-checked-changed` - Run on the input's `change`, through
    `assets/js/ui/events.js`.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  Renders a switch component.

  ## Props
    * `:id` - The id of the input
    * `:name` - The name of the input
    * `:class` - Additional CSS classes, on the input (the track)
    * `:value` - The current value of the switch
    * `:default-value` - The default value of the switch
    * `:field` - Phoenix form field
    * `:disabled` - Whether the switch is disabled
    * `:on-checked-changed` - An event name or a `Phoenix.LiveView.JS`, run on change
  """
  attr :id, :string, default: nil
  attr :name, :string, default: nil
  attr :class, :string, default: nil
  attr :value, :any, default: nil
  attr :"default-value", :any, values: [true, false, "true", "false"], default: false
  attr :checked, :boolean
  attr :disabled, :boolean, default: false

  attr :part, :string,
    default: "input",
    doc: "The checkbox's `data-part`, for a caller that names it"

  attr :"on-checked-changed", :any, default: nil, doc: "Handler for value change event"

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:active]"

  attr :rest, :global

  def switch(assigns) do
    assigns =
      assigns
      |> prepare_assign()
      |> then(fn assigns ->
        assign_new(assigns, :checked, fn -> normalize_boolean(assigns.value) end)
      end)
      |> assign(:on_checked_changed, command(assigns[:"on-checked-changed"]))

    # No `aria-checked`: the input's own `checked` is announced, and a static
    # `aria-checked` would go stale on the first toggle.
    ~H"""
    <span data-component="switch" data-part="root" class="relative inline-flex shrink-0 items-center">
      <input :if={!@disabled && @name} type="hidden" name={@name} value="false" />
      <input
        type="checkbox"
        role="switch"
        id={@id}
        name={@name}
        value="true"
        checked={@checked}
        disabled={@disabled}
        data-part={@part}
        data-on-checked-changed={@on_checked_changed}
        class={
          [
            classes([
              # A 32x20 track (36x22 at touch): grey when off, the accent
              # when on.
              "peer h-switch-track-h w-switch-track-w shrink-0 cursor-pointer appearance-none rounded-full bg-switch-track shadow-switch-track transition-colors ax-focus checked:bg-primary disabled:cursor-not-allowed disabled:opacity-50",
              @class
            ]),
            # Outside `classes/1`: tw_merge reads a background image as the
            # same property as `bg-switch-track` and drops the fill.
            "bg-(image:--ax-switch-track-layers) checked:bg-(image:--ax-switch-track-layers-on)"
          ]
        }
        {@rest}
      />
      <span
        data-part="thumb"
        class={
          # A 16px white handle, shaded by `::before`. `left-ax-50` (2px) is
          # the inset `--spacing-switch-travel` subtracts twice; keep them in
          # step.
          classes([
            "pointer-events-none absolute left-ax-50 block size-switch-handle rounded-full bg-switch-handle shadow-switch-handle",
            "before:absolute before:inset-px before:rounded-full before:bg-linear-to-b before:from-transparent before:to-(--ax-switch-handle-shade)",
            "transition-[transform,width,height] duration-state",
            "peer-checked:size-switch-handle-on peer-checked:translate-x-(--spacing-switch-travel)",
            "peer-disabled:opacity-50"
          ])
        }
      />
    </span>
    """
  end

  defp normalize_boolean(value) do
    case value do
      "true" -> true
      "false" -> false
      true -> true
      false -> false
      _ -> false
    end
  end
end
