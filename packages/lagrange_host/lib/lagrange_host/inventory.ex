defmodule LagrangeHost.Inventory do
  @moduledoc """
  The host a `mix host.*` task acts on, read from the product's Ansible inventory
  (`deployment/FR-079`).

  Without a name, the single host of the `platform` group; several hosts are refused
  with their names listed. A host with no `ansible_host` is refused rather than guessed.

  The products a host serves are `lagrange_products` of the inventory's `all` vars or of
  a `group_vars/all` file beside it (`deployment/FR-094`).
  """

  @type host :: %{name: String.t(), ssh: String.t()}

  @doc "The host `name` names, or the only `platform` host when `name` is nil."
  @spec resolve(LagrangeHost.config(), Path.t(), String.t() | nil) ::
          {:ok, host()} | {:error, String.t()}
  def resolve(config, root, name \\ nil) do
    path = Path.expand(config.inventory, root)

    with {:ok, inventory} <- read(path),
         {:ok, hosts} <- hosts(inventory, path),
         {:ok, chosen} <- choose(hosts, name, path) do
      address(chosen, hosts[chosen], path)
    end
  end

  defp read(path) do
    case YamlElixir.read_from_file(path) do
      {:ok, %{} = inventory} -> {:ok, inventory}
      {:ok, _} -> {:error, "#{path} is not an Ansible inventory"}
      {:error, %{__exception__: true} = error} -> {:error, "#{path}: #{Exception.message(error)}"}
      {:error, reason} -> {:error, "#{path}: #{inspect(reason)}"}
    end
  end

  defp hosts(inventory, path) do
    all = get_in(inventory, ["all", "hosts"]) || %{}
    platform = get_in(inventory, ["all", "children", "platform", "hosts"]) || %{}
    names = if map_size(platform) > 0, do: Map.keys(platform), else: Map.keys(all)

    case names do
      [] -> {:error, "#{path} lists no host"}
      names -> {:ok, Map.new(names, &{&1, Map.get(all, &1) || %{}})}
    end
  end

  defp choose(hosts, nil, path) do
    case Map.keys(hosts) do
      [only] ->
        {:ok, only}

      names ->
        {:error,
         "#{path} has several platform hosts (#{Enum.join(Enum.sort(names), ", ")}); pass --host NAME"}
    end
  end

  defp choose(hosts, name, path) do
    if Map.has_key?(hosts, name),
      do: {:ok, name},
      else:
        {:error, "#{path} has no host #{name} (#{Enum.join(Enum.sort(Map.keys(hosts)), ", ")})"}
  end

  defp address(name, vars, path) do
    case vars do
      %{"ansible_host" => host} when is_binary(host) ->
        user = vars["ansible_user"]
        {:ok, %{name: name, ssh: if(user, do: "#{user}@#{host}", else: host)}}

      _ ->
        {:error, "#{path}: host #{name} has no ansible_host; add it to the inventory"}
    end
  end

  @doc false
  @spec port_overlap(LagrangeHost.config(), Path.t()) :: :ok | {:error, String.t()}
  def port_overlap(config, root) do
    path = Path.expand(config.inventory, root)

    claims =
      for product <- products(path),
          {_slot, slot} <- Map.get(product, "slots") || %{},
          {kind, port} <- Map.take(slot, ["port_base", "dist_port"]),
          do: {port, product["name"], kind}

    claims
    |> Enum.group_by(&elem(&1, 0))
    |> Enum.sort()
    |> Enum.find_value(:ok, fn {port, claims} ->
      case claims |> Enum.map(&elem(&1, 1)) |> Enum.uniq() do
        [_one] -> nil
        names -> {:error, "#{Enum.join(names, " and ")} both claim port #{port}"}
      end
    end)
  end

  defp products(path) do
    inventory =
      case read(path) do
        {:ok, inventory} -> [get_in(inventory, ["all", "vars"]) || %{}]
        {:error, _} -> []
      end

    group_vars =
      for file <- Path.wildcard(Path.join(Path.dirname(path), "group_vars/all/*.{yml,yaml}")),
          {:ok, %{} = vars} <- [YamlElixir.read_from_file(file)],
          do: vars

    Enum.find_value(inventory ++ group_vars, [], &Map.get(&1, "lagrange_products"))
  end
end
