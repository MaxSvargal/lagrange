defmodule LagrangeHost.Allocation do
  @moduledoc """
  A tenant's ports and subordinate ids, from its index alone (`deployment/FR-228`).

  A tenant row is a `lagrange_tenants` entry as the declaration writes it: `name`,
  `index` from 0 to 15, and whatever else it carries (`domains`, `extensions`,
  `serving_path`, `routes`). Its allocated row is that row with the numbers added, and with
  `routes` set to the default when the row leaves them out (`deployment/FR-1940`): `web` on its
  domains at each slot's `port_base`, and `admin` on `admin.` and its first domain at
  `port_base + 5`. Index 0 and 1 are the numbers the live
  shared host already serves on, which is why the constants are these.

  Every key is a string, so an allocated row is byte for byte the entry of
  `lagrange_host_allocation` in `allocation.yml` and the tenant's row in the ledger.
  """
  @moduledoc tier: :internal

  @max_index 15
  @slot_width 6
  @subid_count 65_536
  @db_connections 22

  @type tenant :: %{required(String.t()) => term()}
  @type row :: %{required(String.t()) => term()}

  @doc """
  Every tenant's allocated row, ordered by index, or the refusal naming the rows: a row
  with no name, a name holding `-`, a name listed twice, an index outside 0 to 15, or one index reused.
  """
  @spec rows([tenant()]) :: {:ok, [row()]} | {:error, String.t()}
  def rows(tenants) when is_list(tenants) do
    with :ok <- named(tenants),
         :ok <- unhyphenated(tenants),
         :ok <- once(Enum.map(tenants, & &1["name"])),
         :ok <- in_range(tenants),
         :ok <- distinct_indexes(tenants),
         do: {:ok, tenants |> Enum.sort_by(& &1["index"]) |> Enum.map(&row/1)}
  end

  @doc "The ports each slot holds from its `port_base`."
  @spec slot_width() :: pos_integer()
  def slot_width, do: @slot_width

  @doc "Every port a row holds: each slot's range and dist port, and its port mapper port."
  @spec ports(row()) :: [non_neg_integer()]
  def ports(%{"slots" => slots, "epmd_port" => epmd}) do
    slot_ports =
      for {_slot, %{"port_base" => base, "dist_port" => dist}} <- Enum.sort(slots),
          port <- [dist | Enum.to_list(base..(base + @slot_width - 1))],
          do: port

    [epmd | slot_ports]
  end

  defp row(%{"index" => i} = tenant) do
    tenant
    |> routes()
    |> Map.merge(%{
      "slots" => %{
        "a" => %{"port_base" => 4000 + 200 * i, "dist_port" => 4370 + 200 * i},
        "b" => %{"port_base" => 4100 + 200 * i, "dist_port" => 4470 + 200 * i}
      },
      "epmd_port" => 4369 + 2 * i,
      "subid_start" => 200_000 + @subid_count * i,
      "subid_count" => @subid_count,
      "db_connections" => @db_connections
    })
  end

  defp routes(%{"routes" => _} = tenant), do: tenant

  defp routes(%{"domains" => [domain | _] = domains} = tenant),
    do:
      Map.put(tenant, "routes", [
        %{"name" => "web", "hosts" => domains, "port_offset" => 0},
        %{"name" => "admin", "hosts" => ["admin." <> domain], "port_offset" => 5}
      ])

  defp routes(tenant), do: tenant

  defp named(tenants) do
    if Enum.all?(tenants, &match?(%{"name" => name} when is_binary(name) and name != "", &1)),
      do: :ok,
      else: {:error, "every row of lagrange_tenants needs a name"}
  end

  # A runtime route's namespace is the name and `-`, so no name may start another's
  # (`deployment/FR-237/S6`).
  defp unhyphenated(tenants) do
    case Enum.find(tenants, &String.contains?(&1["name"], "-")) do
      nil ->
        :ok

      %{"name" => name} ->
        {:error,
         "#{name} holds a -, and a tenant name holds none: its runtime routes' prefix is the name and -"}
    end
  end

  defp once(names) do
    case names -- Enum.uniq(names) do
      [] -> :ok
      [name | _] -> {:error, "#{name} is listed twice in lagrange_tenants"}
    end
  end

  defp in_range(tenants) do
    case Enum.reject(tenants, &match?(%{"index" => i} when i in 0..@max_index//1, &1)) do
      [] ->
        :ok

      outside ->
        named =
          Enum.map_join(outside, " and ", fn
            %{"name" => name, "index" => i} -> "#{name} sets index #{inspect(i)}"
            %{"name" => name} -> "#{name} sets no index"
          end)

        {:error,
         "#{named}; an index runs from 0 to #{@max_index}, and a machine with more tenants needs another port plan"}
    end
  end

  defp distinct_indexes(tenants) do
    tenants
    |> Enum.group_by(& &1["index"], & &1["name"])
    |> Enum.sort()
    |> Enum.find_value(:ok, fn
      {i, [_, _ | _] = names} ->
        {:error,
         "#{Enum.join(names, " and ")} both set index #{i}; an index is never reused, so give one the next free index"}

      _ ->
        nil
    end)
  end
end
