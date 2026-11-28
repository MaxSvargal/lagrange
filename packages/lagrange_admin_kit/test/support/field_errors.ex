defmodule LagrangeAdminKit.FieldErrors do
  @moduledoc "The error text a rendered form shows under one input."

  import Phoenix.LiveViewTest, only: [render: 1]

  @doc "The text of the error beside the input named `name`, or `\"\"`."
  @spec under(Phoenix.LiveViewTest.View.t(), String.t()) :: String.t()
  def under(view, name) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(".fieldset")
    |> Enum.filter(&(&1 |> LazyHTML.query("[name='#{name}']") |> Enum.count() > 0))
    |> Enum.map_join(" ", &(&1 |> LazyHTML.query("p.text-error") |> LazyHTML.text()))
    |> String.trim()
  end
end
