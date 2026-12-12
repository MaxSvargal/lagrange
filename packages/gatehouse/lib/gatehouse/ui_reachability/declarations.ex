defmodule Gatehouse.UiReachability.Declarations do
  @moduledoc """
  The actions a UI declaration targets (`verification/FR-9163`): a Spark DSL
  module with an `sdui` section, as `ash_sdui` writes one on a resource or for
  one (`for_resource`). An entity's `target: {:ash_action, a}` (an intent
  without a target names its own action), its `action:` and `read_action:`,
  a field's relationship read and a view's default action by its name
  (`index`, `show` read; `new` creates; `edit` updates) each count, when the
  resource has that action.
  """
  @moduledoc tier: :internal
  @compile {:no_warn_undefined, [Spark.Dsl.Extension, Ash.Resource.Info]}

  @section [:sdui]
  @view_defaults %{index: :read, show: :read, new: :create, edit: :update}

  @doc "Whether `module` holds a UI declaration."
  def declaration?(module) do
    Code.ensure_loaded?(module) and function_exported?(module, :spark_dsl_config, 0) and
      Map.has_key?(module.spark_dsl_config(), @section)
  end

  @doc "The `{resource, action}` pairs the declaration in `module` targets."
  def calls(module) do
    resource = Spark.Dsl.Extension.get_opt(module, @section, :for_resource, module)

    for entity <- Spark.Dsl.Extension.get_entities(module, @section) || [],
        {target, action} <- entity_calls(entity, resource),
        Code.ensure_loaded?(target) and Ash.Resource.Info.resource?(target),
        Ash.Resource.Info.action(target, action) != nil,
        uniq: true,
        do: {target, action}
  end

  defp entity_calls(entity, resource) do
    target(entity, resource) ++
      view(entity, resource) ++ field(entity, resource) ++ named(entity, :action, resource)
  end

  defp target(%{target: {:ash_action, action}}, resource), do: [{resource, action}]
  defp target(%{target: nil, name: name}, resource), do: [{resource, name}]
  defp target(_entity, _resource), do: []

  defp view(%{recipe: _, name: name, action: nil, read_action: nil}, resource),
    do: for(action <- List.wrap(@view_defaults[name]), do: {resource, action})

  defp view(%{recipe: _} = view, resource), do: named(view, :read_action, resource)
  defp view(_entity, _resource), do: []

  defp field(%{relationship: relationship, read_action: read}, resource)
       when is_atom(relationship) and not is_nil(relationship) do
    case Ash.Resource.Info.relationship(resource, relationship) do
      %{destination: destination} -> [{destination, read || primary_read(destination)}]
      nil -> []
    end
  end

  defp field(%{read_action: _, recipe: _}, _resource), do: []
  defp field(%{read_action: _} = field, resource), do: named(field, :read_action, resource)
  defp field(_entity, _resource), do: []

  defp named(entity, key, resource) do
    case Map.get(entity, key) do
      action when is_atom(action) and not is_nil(action) -> [{resource, action}]
      _none -> []
    end
  end

  defp primary_read(resource) do
    case Ash.Resource.Info.primary_action(resource, :read) do
      %{name: name} -> name
      nil -> nil
    end
  end
end
