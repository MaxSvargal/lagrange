defmodule LagrangeGen.Recipes do
  @moduledoc """
  The domains the kit builds whole: each recipe in
  `priv/recipes/` is a plan of entities, traits, operations and items that
  the Planner lays under the plan it writes for the brief.
  """
  @moduledoc tier: :public

  alias LagrangeGen.Plan
  alias LagrangeGen.Traits

  @root Path.expand("../../priv/recipes", __DIR__)
  @field_types ~w(string text integer decimal boolean date datetime choice file member)

  for file <- Path.wildcard(Path.join(@root, "*.json")), do: @external_resource(file)

  @recipes @root
           |> Path.join("*.json")
           |> Path.wildcard()
           |> Enum.sort()
           |> Map.new(fn file ->
             recipe = file |> File.read!() |> JSON.decode!()
             {recipe["id"], recipe}
           end)

  @doc "The recipes' ids."
  def ids, do: @recipes |> Map.keys() |> Enum.sort()

  @doc "The recipe `id`: its `name`, `summary`, `words` and `plan`."
  def fetch(id) when is_binary(id), do: Map.fetch(@recipes, id)
  def fetch(_id), do: :error

  @doc """
  The plan of the recipe `id`, its entries marked `"source": "agent"` as the
  Planner's are, so a design laid over it keeps them; `nil` when there is none.
  """
  def plan(id) do
    case fetch(id) do
      {:ok, %{"plan" => plan}} -> Plan.patch(%Plan{render: plan["render"] || "live"}, plan)
      :error -> nil
    end
  end

  @doc """
  The recipe a brief chose, as `{id, items}`: its id and the items of it in
  `known`; `nil` when `id` names no recipe.
  """
  def chosen(id, known) do
    case fetch(id) do
      {:ok, %{"plan" => plan}} -> {id, Enum.filter(plan["items"] || [], &(&1 in known))}
      :error -> nil
    end
  end

  @doc "One line per recipe for the Planner's brief: id, name, summary, entities with traits, items."
  def lines do
    Enum.map(ids(), fn id ->
      {:ok, recipe} = fetch(id)
      plan = recipe["plan"]
      entities = Enum.map_join(plan["entities"] || [], ", ", &entity_line/1)
      items = Enum.join(plan["items"] || [], ", ")

      [
        "- `#{id}` (#{recipe["name"]}): #{recipe["summary"]}",
        if(entities != "", do: " Entities: #{entities}."),
        if(items != "", do: " Items: #{items}.")
      ]
      |> Enum.reject(&is_nil/1)
      |> Enum.join()
    end)
  end

  defp entity_line(entity) do
    case entity |> Traits.of() |> Map.keys() |> Enum.sort() do
      [] -> entity["name"]
      traits -> "#{entity["name"]} (#{Enum.join(traits, ", ")})"
    end
  end

  @doc """
  What in the recipe `id` the kit would not build: traits it does not know,
  field types it has none of, items outside `items`, operations or
  relations naming an entity the recipe lacks.
  """
  def problems(id, items) do
    {:ok, %{"plan" => plan}} = fetch(id)
    entities = plan["entities"] || []
    names = Enum.map(entities, & &1["name"])

    traits =
      for entity <- entities,
          trait <- trait_names(entity["traits"]),
          trait not in Traits.names(),
          do: {:trait, entity["name"], trait}

    types =
      for entity <- entities,
          field <- entity["fields"] || [],
          field["type"] not in @field_types,
          do: {:type, entity["name"], field["name"], field["type"]}

    relations =
      for entity <- entities,
          relation <- entity["relations"] || [],
          relation["target"] not in names,
          do: {:relation, entity["name"], relation["target"]}

    operations =
      for operation <- plan["operations"] || [],
          operation["entity"] not in names,
          do: {:operation, operation["slug"], operation["entity"]}

    unknown = for item <- plan["items"] || [], item not in items, do: {:item, item}

    traits ++ types ++ relations ++ operations ++ unknown
  end

  defp trait_names(%{} = traits), do: Map.keys(traits)

  defp trait_names(traits) when is_list(traits),
    do: Enum.map(traits, &if(is_map(&1), do: &1["name"], else: &1))

  defp trait_names(_traits), do: []
end
