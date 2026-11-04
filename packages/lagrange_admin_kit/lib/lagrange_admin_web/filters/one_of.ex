defmodule LagrangeAdminWeb.Filters.OneOf do
  @moduledoc """
  A select filter whose options are the filtered attribute's `one_of`
  constraint, read from the page's resource at runtime
  (`admin-console/FR-057`).
  """
  @moduledoc tier: :public
  use AshBackpex.Filters.Select

  alias Backpex.Filters.Select, as: SelectFilter

  @impl Backpex.Filter
  def label, do: "Value"

  @impl Backpex.Filters.Select
  def prompt, do: "Any"

  @impl Backpex.Filters.Select
  def options(%{live_resource: live_resource, field: field}), do: values(live_resource, field)
  def options(_assigns), do: []

  @doc "The constraint's values, in declared order, as `{label, value}` pairs."
  @spec values(module(), atom()) :: [{String.t(), String.t()}]
  def values(live_resource, field) do
    case Ash.Resource.Info.attribute(live_resource.adapter_config(:resource), field) do
      %{constraints: constraints} ->
        for value <- Keyword.get(constraints, :one_of, []),
            do: {value |> to_string() |> String.replace("_", " "), to_string(value)}

      nil ->
        []
    end
  end

  @impl Backpex.Filter
  def changeset(changeset, field, %{live_resource: live_resource}) do
    SelectFilter.changeset(changeset, field, values(live_resource, field))
  end

  @impl Backpex.Filter
  def render(assigns) do
    assigns
    |> assign(:options, [
      {assigns.value |> to_string() |> String.replace("_", " "), assigns.value}
    ])
    |> SelectFilter.render()
  end

  @impl Backpex.Filter
  def render_form(assigns) do
    assigns
    |> assign(:options, values(assigns.live_resource, assigns.field))
    |> assign(:prompt, prompt_for(assigns.live_resource, assigns.field))
    |> SelectFilter.render_form()
  end

  defp prompt_for(live_resource, field) do
    config = live_resource.filters() |> Keyword.get(field, %{})

    case config do
      %{prompt: prompt} -> prompt
      %{label: label} -> "Any " <> String.downcase(label)
      _ -> prompt()
    end
  end
end
