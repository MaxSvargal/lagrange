defmodule LagrangeWeb.Screen.Picker do
  @moduledoc """
  The options a screen's reference picker offers (`web-shell/FR-425`): the
  rows of the referenced resource its read policy lets the actor read,
  through the relationship's own filter and sort. `LagrangeWeb.Screen.Dsl`
  sets it on every relationship field that names no `options_query`.
  """
  @moduledoc tier: :internal

  @doc false
  def readable(query, %{live_resource: live_resource, name: relationship} = assigns) do
    live_resource.adapter_config(:resource)
    |> AshBackpex.RelationshipOptions.apply_options_query(relationship, query, assigns)
  end
end
