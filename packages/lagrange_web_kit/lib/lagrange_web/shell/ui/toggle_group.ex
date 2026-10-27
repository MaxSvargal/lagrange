defmodule LagrangeWeb.Shell.UI.ToggleGroup do
  @moduledoc false
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @variants %{
    "default" => "bg-transparent",
    "outline" => "border border-input bg-transparent ax-wash-hover hover:text-accent-foreground"
  }

  @sizes %{
    "default" => "h-control-100 px-ax-200 text-sm",
    "sm" => "h-control-75 px-ax-100 text-xs",
    "lg" => "h-control-200 px-ax-300 text-sm"
  }

  @doc """
  A set of two-state buttons that can be toggled on or off.

  ## Example:

    <.toggle_group name="style" type="single" value="bold">
      <.toggle_group_item value="bold" builder={builder} aria-label="Toggle bold">
        <.icon name="lucide-bold" class="h-4 w-4" />
      </.toggle_group_item>
      <.toggle_group_item value="italic" builder={builder} aria-label="Toggle italic">
        <.icon name="lucide-italic" class="h-4 w-4" />
      </.toggle_group_item>
      <.toggle_group_item value="underline" builder={builder} aria-label="Toggle underline">
        <.icon name="lucide-underline" class="h-4 w-4" />
      </.toggle_group_item>
    </.toggle_group>
  """
  attr :name, :string, default: nil
  attr :multiple, :any, values: [true, false, "true", "false"], default: false

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :"default-value", :any, values: [true, false, "true", "false"]

  attr :value, :string,
    default: nil,
    doc:
      "The value of the toggle group. It's a single value for single type and a list of values for multiple type."

  attr :disabled, :boolean, default: false
  attr :class, :string, default: nil
  attr :variant, :string, values: Map.keys(@variants), default: "default"
  attr :size, :string, values: Map.keys(@sizes), default: "default"
  attr :rest, :global
  slot :inner_block

  def toggle_group(assigns) do
    assigns = prepare_assign(assigns)

    assigns =
      assign_new(assigns, :checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns.multiple)
      end)

    ensure_valid_value_type!(assigns)

    ~H"""
    <div class={classes(["flex items-center justify-center gap-ax-50", @class])}>
      {render_slot(@inner_block, assigns)}
    </div>
    """
  end

  defp ensure_valid_value_type!(%{value: value, multiple: multiple} = _assigns) do
    cond do
      multiple and not is_list(value) ->
        raise ArgumentError, "The value of the toggle group must be a list for multiple type."

      not multiple and not (is_nil(value) or is_binary(value)) ->
        raise ArgumentError,
              "The value of the toggle group must be a single value for single type."

      true ->
        nil
    end
  end

  attr :class, :string, default: nil
  attr :disabled, :boolean, default: false
  attr :value, :string, default: nil
  attr :builder, :map, required: true, doc: "The builder context of toggle group."
  attr :rest, :global
  slot :inner_block

  def toggle_group_item(%{builder: %{multiple: true}} = assigns) do
    assigns =
      assigns
      |> assign(:variant_class, face(assigns.builder))
      |> assign(:checked, assigns.value in assigns.builder.value)

    ~H"""
    <button
      onclick="this.querySelector('.toggle-input').click()"
      type="button"
      disabled={@disabled || @builder.disabled}
      class={
        classes([
          # `ax-focus` is on the button, not the input: the input is hidden
          # and exists only to be submitted.
          "ax-transition inline-flex items-center justify-center rounded-md font-medium ax-wash-hover hover:text-muted-foreground disabled:pointer-events-none disabled:opacity-50 has-[:checked]:bg-accent has-[:checked]:text-accent-foreground ax-focus",
          @variant_class,
          @class
        ])
      }
    >
      <input
        type="checkbox"
        class="toggle-input hidden"
        name={@builder.name}
        value={@value}
        checked={@checked}
        {@rest}
      />
      {render_slot(@inner_block)}
    </button>
    """
  end

  # single type
  def toggle_group_item(assigns) do
    assigns =
      assigns
      |> assign(:variant_class, face(assigns.builder))
      |> assign(:checked, assigns.value == assigns.builder.value)

    ~H"""
    <button
      onclick="this.querySelector('.toggle-input').click()"
      type="button"
      disabled={@disabled || @builder.disabled}
      class={
        classes([
          # `ax-focus` is on the button, not the input: the input is hidden
          # and exists only to be submitted.
          "ax-transition inline-flex items-center justify-center rounded-md font-medium ax-wash-hover hover:text-muted-foreground disabled:pointer-events-none disabled:opacity-50 has-[:checked]:bg-accent has-[:checked]:text-accent-foreground ax-focus",
          @variant_class,
          @class
        ])
      }
    >
      <input
        type="radio"
        class="toggle-input hidden"
        name={@builder.name}
        value={@value}
        checked={@checked}
        {@rest}
      />
      {render_slot(@inner_block)}
    </button>
    """
  end

  defp face(%{variant: variant, size: size}), do: "#{@sizes[size]} #{@variants[variant]}"
end
