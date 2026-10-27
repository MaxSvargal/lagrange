defmodule LagrangeWeb.Shell.UI.Toggle do
  @moduledoc false
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @variants %{
    "default" => "bg-transparent",
    "outline" => "border border-input bg-transparent ax-wash-hover hover:text-accent-foreground"
  }

  @sizes %{
    "default" => "h-control-85 px-ax-100",
    "sm" => "h-control-75 px-ax-100",
    "lg" => "h-control-100 px-ax-200"
  }

  @doc """
  Toggle component, A two-state button that can be either on or off.

  ## Example:

      <.toggle value="true" size="sm" variant="outline">Bold</.toggle>
  """
  attr :id, :any, default: nil
  attr :name, :any, default: nil

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :value, :any, default: nil
  attr :"default-value", :any, values: [true, false, "true", "false"], default: false

  attr :disabled, :boolean, default: false
  attr :variant, :string, values: Map.keys(@variants), default: "default"
  attr :size, :string, values: Map.keys(@sizes), default: "default"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def toggle(assigns) do
    assigns =
      prepare_assign(assigns)

    assigns =
      assigns
      |> assign_new(:checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns.value)
      end)
      |> assign(:variant_class, face(assigns))

    ~H"""
    <%!-- The `id` and `@rest` go on the button, the only pressable element;
          the hidden checkbox takes `#{id}-input` and still holds the state
          (`has-[:checked]`) and what the form posts.

          ⚠️ The handler assigns `checked` rather than `.click()`: a synthetic
          click bubbles to the button's `phx-click`, running it twice. --%>
    <button
      id={@id}
      onclick="const i = this.querySelector('.toggle-input'); i.checked = !i.checked"
      disabled={@disabled}
      type="button"
      {@rest}
      class={
        classes([
          "inline-flex items-center justify-center rounded-full text-sm font-medium text-foreground-tertiary transition-colors ax-focus ax-wash-hover hover:text-foreground-secondary disabled:pointer-events-none disabled:opacity-50 has-[:checked]:bg-accent has-[:checked]:text-accent-foreground",
          @variant_class,
          @class
        ])
      }
    >
      <input type="hidden" name={@name} value="false" />
      <input
        type="checkbox"
        class="toggle-input hidden"
        id={@id && "#{@id}-input"}
        name={@name}
        value="true"
        checked={@checked}
      />
      {render_slot(@inner_block)}
    </button>
    """
  end

  defp face(%{variant: variant, size: size}), do: "#{@sizes[size]} #{@variants[variant]}"
end
