defmodule LagrangeWeb.Screen.Decimal do
  @moduledoc """
  The Backpex field a screen draws money and quantities with
  (`web-shell/FR-413`): the value through `LagrangeWeb.Format.decimal/2` in
  the reader's locale at its own scale, and Backpex's number input in a form.
  """
  @moduledoc tier: :extension

  use Backpex.Field, config_schema: []

  @impl Backpex.Field
  def render_value(assigns) do
    ~H"""
    <p class={@live_action in [:index, :resource_action] && "truncate"}>
      {LagrangeWeb.Format.decimal(@value, nil)}
    </p>
    """
  end

  @impl Backpex.Field
  defdelegate render_form(assigns), to: Backpex.Fields.Number
end
