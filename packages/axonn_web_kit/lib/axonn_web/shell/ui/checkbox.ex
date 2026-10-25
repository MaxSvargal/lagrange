defmodule AxonnWeb.Shell.UI.Checkbox do
  @moduledoc """
  Implementation of checkbox component from https://ui.shadcn.com/docs/components/checkbox

  ## Examples:

      <.checkbox name="terms" id="terms" />

      <div class="flex items-center space-x-2">
        <.checkbox id="terms" name="terms" />
        <.label for="terms">Accept terms and conditions</.label>
      </div>

      <.checkbox id="remember_me" name="remember_me" label="Remember me" />

      <.form for={@form} as={:user} phx-change="validate">
        <.checkbox field={@form[:accept_terms]} label="I accept the terms and conditions" />
      </.form>
  """
  @moduledoc tier: :internal, facade: AxonnWeb.Shell.UI
  use AxonnWeb.Shell.UI, :component

  @doc """
  Renders a checkbox input in the kit's styling.

  ## Options

  * `:id` - The id to apply to the checkbox
  * `:name` - The name to apply to the input field
  * `:value` - The current value of the checkbox
  * `:default-value` - The default value of the checkbox, either `true`, `false`, "true", "false"
  * `:disabled` - Whether the checkbox is disabled
  * `:field` - A Phoenix form field
  * `:class` - Additional classes to add to the checkbox
  """
  attr :name, :any, default: nil
  attr :value, :any, default: nil
  attr :"default-value", :any, values: [true, false, "true", "false"], default: false
  attr :field, Phoenix.HTML.FormField
  attr :class, :string, default: nil
  attr :rest, :global

  def checkbox(assigns) do
    assigns =
      prepare_assign(assigns)

    assigns =
      assign_new(assigns, :checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns.value)
      end)

    # No CSS restyles a native check mark, so `appearance-none` removes it and
    # a decorative `lucide-check` glyph shows through `peer-checked:`. The
    # `<input>` is still the real checkbox. `size-checkbox` is 16px (20px at
    # touch).
    ~H"""
    <span class="relative inline-flex size-checkbox shrink-0 items-center justify-center text-primary-foreground">
      <input type="hidden" name={@name} value="false" />
      <input
        type="checkbox"
        class={
          classes([
            "peer absolute inset-0 size-full m-0 cursor-pointer appearance-none rounded-sm border border-primary bg-background transition-colors ax-focus checked:border-primary checked:bg-primary disabled:cursor-not-allowed disabled:opacity-50",
            @class
          ])
        }
        name={@name}
        value="true"
        checked={@checked}
        {@rest}
      />
      <.icon
        name="lucide-check"
        data-part="check"
        class="pointer-events-none relative hidden size-full peer-checked:block"
      />
    </span>
    """
  end
end
