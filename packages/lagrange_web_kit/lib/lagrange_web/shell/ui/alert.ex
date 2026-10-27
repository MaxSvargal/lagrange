defmodule LagrangeWeb.Shell.UI.Alert do
  @moduledoc """
  Alert for status, warnings, or contextual feedback: a title and a
  description, with a variant for severity.

  ## Examples:

      <.alert>
        <.alert_title>Note</.alert_title>
        <.alert_description>This is a standard informational alert.</.alert_description>
      </.alert>

      <.alert variant="destructive">
        <.alert_title>Error</.alert_title>
        <.alert_description>
          There was a problem with your request. Please try again.
        </.alert_description>
      </.alert>

      <.alert>
        <.icon name="lucide-circle-check" class="mr-3 size-4" />
        <.alert_title>Success</.alert_title>
        <.alert_description>Your changes have been saved successfully.</.alert_description>
      </.alert>
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @variants %{
    "default" => "bg-background text-foreground",
    "destructive" =>
      "bg-background border-destructive/50 text-on-destructive dark:border-destructive [&>span]:text-on-destructive"
  }

  @doc """
  Renders an alert container.

  ## Options

  * `:variant` - The visual style of the alert. Available variants:
    * `"default"` - Standard alert styling (default)
    * `"destructive"` - Red-tinted styling for errors and warnings
  * `:class` - Additional CSS classes to apply to the alert container.

  ## Examples

      <.alert>
        <.alert_title>Information</.alert_title>
        <.alert_description>This is an informational message.</.alert_description>
      </.alert>

      <.alert variant="destructive" class="mt-4">
        <.alert_title>Warning</.alert_title>
        <.alert_description>This action cannot be undone.</.alert_description>
      </.alert>
  """
  attr :variant, :string, default: "default", values: Map.keys(@variants)
  attr :class, :string, default: nil
  slot :inner_block, required: true
  attr :rest, :global, default: %{}

  def alert(assigns) do
    # `role` is read from the globals and rendered once: a literal
    # `role="alert"` plus a `role` in `{@rest}` emits both, and the browser
    # keeps the first.
    assigns =
      assigns
      |> assign(:variant_class, Map.fetch!(@variants, assigns.variant))
      |> assign(:role, Map.get(assigns.rest, :role, "alert"))
      |> assign(:rest, Map.delete(assigns.rest, :role))

    ~H"""
    <div
      role={@role}
      data-part="root"
      class={
        classes([
          "relative w-full rounded-lg border border-border p-4 [&>span~*]:pl-7 [&>span+div]:translate-y-[-3px] [&>span]:absolute [&>span]:left-4 [&>span]:top-4",
          @variant_class,
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  Renders an alert title.

  The title component is used to provide a concise heading for the alert message.

  ## Options

  * `:class` - Additional CSS classes to apply to the title.

  ## Examples

      <.alert_title>Success</.alert_title>
      <.alert_title class="text-on-primary">Important Notice</.alert_title>
  """
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled form name value)
  slot :inner_block, required: true

  def alert_title(assigns) do
    ~H"""
    <h5
      class={
        classes([
          "mb-1 font-medium leading-none tracking-tight",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </h5>
    """
  end

  @doc """
  Renders an alert description.

  The description provides more detailed information about the alert message.

  ## Options

  * `:class` - Additional CSS classes to apply to the description.

  ## Examples

      <.alert_description>Your account has been updated successfully.</.alert_description>
      <.alert_description class="text-muted-foreground">
        Please review the changes before continuing.
      </.alert_description>
  """
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled form name value)
  slot :inner_block, required: true

  def alert_description(assigns) do
    ~H"""
    <div
      class={
        classes([
          "text-sm [&_p]:leading-relaxed",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </div>
    """
  end
end
