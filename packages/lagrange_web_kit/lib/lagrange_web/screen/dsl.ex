defmodule LagrangeWeb.Screen.Dsl do
  @moduledoc """
  The checks `LagrangeWeb.Screen` adds to AshBackpex's section, run before
  AshBackpex derives the page (`web-shell/FR-429`, `web-shell/FR-425`): a
  field the resource lacks fails naming the screen and the field, a
  `Ash.Type.Decimal` field with no `module` is drawn by
  `LagrangeWeb.Screen.Decimal`, a reference's picker offers only the rows
  the actor may read (`LagrangeWeb.Screen.Picker`), an item action built on
  `LagrangeWeb.Screen.Action` is keyed by the Ash action it runs, and
  delete runs as the actor through `LagrangeWeb.Screen.Delete`. A screen
  over a tenant-scoped resource fails: the AshBackpex adapter passes no
  tenant.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Extension, transformers: [LagrangeWeb.Screen.Dsl.Check]
end

defmodule LagrangeWeb.Screen.Dsl.Check do
  @moduledoc false
  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @references [:belongs_to, :has_many, :many_to_many]

  @impl true
  def before?(AshBackpex.LiveResource.Transformers.GenerateBackpex), do: true
  def before?(_transformer), do: false

  @impl true
  def transform(dsl) do
    screen = Transformer.get_persisted(dsl, :module)
    resource = Transformer.get_option(dsl, [:backpex], :resource)
    Code.ensure_compiled!(resource)

    if strategy = Ash.Resource.Info.multitenancy_strategy(resource) do
      raise Spark.Error.DslError,
        module: screen,
        path: [:backpex, :resource],
        message:
          "#{inspect(screen)} is over #{inspect(resource)}, which is tenant-scoped " <>
            "(#{inspect(strategy)}); a screen cannot pass the tenant yet, so it would " <>
            "read and write with none"
    end

    dsl =
      dsl
      |> Transformer.get_entities([:backpex, :fields])
      |> Enum.reduce(dsl, fn field, dsl ->
        case type(resource, field.attribute) do
          nil ->
            raise Spark.Error.DslError,
              module: screen,
              path: [:backpex, :fields, field.attribute],
              message:
                "#{inspect(screen)} lists the field #{inspect(field.attribute)}, " <>
                  "which #{inspect(resource)} does not have"

          Ash.Type.Decimal when is_nil(field.module) ->
            replace(dsl, field, module: LagrangeWeb.Screen.Decimal)

          type when type in @references and is_nil(field.options_query) ->
            replace(dsl, field, options_query: &LagrangeWeb.Screen.Picker.readable/2)

          _type ->
            dsl
        end
      end)

    for action <- Transformer.get_entities(dsl, [:backpex, :item_actions]),
        runs = runs(action.module),
        runs not in [nil, action.name] do
      raise Spark.Error.DslError,
        module: screen,
        path: [:backpex, :item_actions, action.name],
        message:
          "#{inspect(screen)} keys the item action #{inspect(action.module)} as " <>
            "#{inspect(action.name)}, but it runs #{inspect(runs)}; key it by the action it runs"
    end

    {:ok, authorized_delete(dsl)}
  end

  defp authorized_delete(dsl) do
    declared = Enum.map(Transformer.get_entities(dsl, [:backpex, :item_actions]), & &1.name)
    stripped = Transformer.get_option(dsl, [:backpex, :item_actions], :strip_default) || []

    if :delete in declared or :delete in stripped,
      do: dsl,
      else:
        Transformer.add_entity(
          dsl,
          [:backpex, :item_actions],
          %AshBackpex.LiveResource.Dsl.ItemAction{
            name: :delete,
            module: LagrangeWeb.Screen.Delete
          }
        )
  end

  defp replace(dsl, field, changes) do
    Transformer.replace_entity(
      dsl,
      [:backpex, :fields],
      struct!(field, changes),
      &(&1.attribute == field.attribute)
    )
  end

  defp type(resource, name) do
    case Ash.Resource.Info.field(resource, name) do
      nil -> nil
      field -> Map.get(field, :type) || Map.get(field, :kind)
    end
  end

  defp runs(module) do
    if Code.ensure_compiled(module) == {:module, module} and
         function_exported?(module, :ash_action, 0),
       do: module.ash_action()
  end
end
