defmodule Axonn.Engine.Evals.Replays.Items do
  @moduledoc """
  Checks and fills a golden set's items as it is published (`agents/FR-284`). Each item gets a unique `key` and a route; a recorded run must
  be the house tenant's, and gives the item its instruction and route; an
  `app_*` item names a `base` whose project is the house tenant's. A
  `template_edit` item is refused, since an operator's edit is not replayed,
  and so is a `design_copy` item, since a copied design ran no stage.
  """
  use Ash.Resource.Change

  alias Axonn.Engine.Run
  alias Axonn.Engine.Routes

  @impl true
  def change(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :items) do
      items when is_list(items) and items != [] ->
        case check(items, house_tenant_id()) do
          {:ok, items} -> Ash.Changeset.force_change_attribute(changeset, :items, items)
          {:error, message} -> Ash.Changeset.add_error(changeset, field: :items, message: message)
        end

      _none ->
        Ash.Changeset.add_error(changeset, field: :items, message: "a golden set needs items")
    end
  end

  @doc "The items with string keys, filled from their runs, or the first refusal."
  @spec check([map()], Ash.UUID.t() | nil) :: {:ok, [map()]} | {:error, String.t()}
  def check(items, house_tenant_id) do
    items
    |> Enum.map(&stringify/1)
    |> Enum.with_index(1)
    |> Enum.reduce_while({:ok, []}, fn {item, index}, {:ok, done} ->
      case item(item, index, house_tenant_id) do
        {:ok, item} -> {:cont, {:ok, [item | done]}}
        {:error, message} -> {:halt, {:error, message}}
      end
    end)
    |> unique_keys()
  end

  defp item(item, index, house) do
    item = Map.put_new(item, "key", "item-#{index}")

    with {:ok, item} <- from_run(item, house),
         {:ok, item} <- route(item),
         :ok <- instruction(item),
         :ok <- base(item, house) do
      {:ok, item}
    end
  end

  defp from_run(%{"run_id" => run_id} = item, house) when is_binary(run_id) do
    case Ash.get(Run, run_id, authorize?: false) do
      {:ok, %{tenant_id: ^house} = run} when not is_nil(house) ->
        {:ok,
         item
         |> Map.put_new("instruction", run.instruction)
         |> Map.put_new("route", run.route && to_string(run.route))}

      {:ok, _other_tenant} ->
        {:error, "item #{item["key"]}: run #{run_id} is not a house-tenant run"}

      {:error, _missing} ->
        {:error, "item #{item["key"]}: run #{run_id} does not exist"}
    end
  end

  defp from_run(item, _house), do: {:ok, item}

  defp route(item) do
    case Enum.find(Routes.names(), &(to_string(&1) == to_string(item["route"]))) do
      :template_edit ->
        {:error, "item #{item["key"]}: a template edit is an operator's edit and is not replayed"}

      :design_copy ->
        {:error, "item #{item["key"]}: a copied design ran no stage and is not replayed"}

      nil ->
        {:error, "item #{item["key"]} names no route"}

      route ->
        {:ok, Map.put(item, "route", to_string(route))}
    end
  end

  defp instruction(%{"instruction" => text}) when is_binary(text) and text != "", do: :ok
  defp instruction(item), do: {:error, "item #{item["key"]} has no instruction"}

  defp base(%{"route" => "app_" <> _rest, "base" => base} = item, house)
       when is_map(base) do
    with %{"project_id" => project_id, "commit" => commit}
         when is_binary(project_id) and is_binary(commit) and commit != "" <- base do
      case Axonn.Engine.Workspace.get_project(project_id) do
        {:ok, %{owner_ref: ^house}} when not is_nil(house) ->
          :ok

        {:ok, _other_tenant} ->
          {:error, "item #{item["key"]}: its base project is not a house-tenant project"}

        {:error, _missing} ->
          {:error, "item #{item["key"]}: its base project does not exist"}
      end
    else
      _incomplete -> no_base(item)
    end
  end

  defp base(%{"route" => "app_" <> _rest} = item, _house), do: no_base(item)
  defp base(_item, _house), do: :ok

  defp no_base(item),
    do: {:error, "item #{item["key"]} on #{item["route"]} names no base project and commit"}

  defp unique_keys({:ok, items}) do
    items = Enum.reverse(items)

    case items |> Enum.frequencies_by(& &1["key"]) |> Enum.find(fn {_k, n} -> n > 1 end) do
      nil -> {:ok, items}
      {key, _n} -> {:error, "item key #{key} is used twice"}
    end
  end

  defp unique_keys(error), do: error

  defp stringify(item), do: Map.new(item, fn {k, v} -> {to_string(k), stringify_value(v)} end)

  defp stringify_value(%{} = map) when not is_struct(map), do: stringify(map)
  defp stringify_value(value), do: value

  @doc "The house tenant's id, or `nil` when there is none yet."
  @spec house_tenant_id() :: Ash.UUID.t() | nil
  def house_tenant_id, do: Axonn.Engine.Tenants.house_tenant_id()
end
