defmodule LagrangeHost.Inventory do
  @moduledoc """
  The host a `mix host.*` task acts on, read from the product's Ansible inventory
  (`deployment/FR-079`).

  Without a name, the single host of the `platform` group (`loop` for a loop host,
  `deployment/FR-247`); several hosts are refused with their names listed. A host with no `ansible_host` is refused rather than guessed.

  The tenants a host serves are `lagrange_tenants` of the inventory's `all` vars or of a
  `group_vars/all` file beside it (`deployment/FR-094`).
  """

  @type host :: %{name: String.t(), ssh: String.t()}

  @doc "The host `name` names, or the only `platform` host when `name` is nil."
  @spec resolve(LagrangeHost.config(), Path.t(), String.t() | nil) ::
          {:ok, host()} | {:error, String.t()}
  def resolve(config, root, name \\ nil) do
    path = Path.expand(config.inventory, root)

    group = group(config)

    with {:ok, inventory} <- read(path),
         {:ok, hosts} <- hosts(inventory, group, path),
         {:ok, chosen} <- choose(hosts, name, group, path) do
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

  defp group(%{kind: :loop_host}), do: "loop"
  defp group(_config), do: "platform"

  defp hosts(inventory, group, path) do
    all = get_in(inventory, ["all", "hosts"]) || %{}
    members = get_in(inventory, ["all", "children", group, "hosts"]) || %{}
    names = if map_size(members) > 0, do: Map.keys(members), else: Map.keys(all)

    case names do
      [] -> {:error, "#{path} lists no host"}
      names -> {:ok, Map.new(names, &{&1, Map.get(all, &1) || %{}})}
    end
  end

  defp choose(hosts, nil, group, path) do
    case Map.keys(hosts) do
      [only] ->
        {:ok, only}

      names ->
        {:error,
         "#{path} has several #{group} hosts (#{Enum.join(Enum.sort(names), ", ")}); pass --host NAME"}
    end
  end

  defp choose(hosts, name, _group, path) do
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

  # The plays the inventory selects (`deployment/FR-227`): the host play for a host repo's
  # `lagrange_tenants`, the tenant play for `lagrange_host`, both, host first, for a product that
  # sets neither or lists its own tenants (`deployment/FR-333`), and a refusal for both.
  @doc false
  @spec plays(LagrangeHost.config(), Path.t()) ::
          {:ok, [:host | :tenant | :loop, ...]} | {:error, String.t()}
  def plays(config, root) do
    path = Path.expand(config.inventory, root)
    vars = inventory_vars(path)

    if config.kind == :loop_host,
      do: loop_plays(vars, path),
      else: product_plays(config.kind, vars, path)
  end

  # A loop host runs the `loop` play, after the host play when it lists tenants, and is never
  # another host's tenant (`deployment/FR-247`, `deployment/FR-296`).
  defp loop_plays(vars, path) do
    cond do
      var(vars, "lagrange_host") ->
        {:error,
         "#{path} sets lagrange_host, and a loop host is never another host's tenant; " <>
           "remove lagrange_host"}

      var(vars, "lagrange_tenants") ->
        {:ok, [:host, :loop]}

      true ->
        {:ok, [:loop]}
    end
  end

  defp product_plays(kind, vars, path) do
    # ⚠️ A guest of the owner form names its owner; it is a tenant until 7.2 deletes the form.
    case {var(vars, "lagrange_tenants"),
          var(vars, "lagrange_host") || var(vars, "lagrange_host_owner")} do
      {nil, nil} ->
        {:ok, [:host, :tenant]}

      {_tenants, nil} when kind == :host ->
        {:ok, [:host]}

      {_tenants, nil} ->
        {:ok, [:host, :tenant]}

      {nil, _host} ->
        {:ok, [:tenant]}

      {_tenants, _host} ->
        {:error,
         "#{path} sets both lagrange_tenants and lagrange_host; a host repo lists its tenants, " <>
           "a tenant names its host, and a product alone on a machine sets neither"}
    end
  end

  # An inventory without `lagrange_tenants` allocates nothing (`deployment/FR-228`). The rows
  # meet the edge parts of the package roles directories `dirs` (`deployment/FR-236`).
  @doc false
  @spec allocation(LagrangeHost.config(), Path.t(), [Path.t()]) ::
          {:ok, [LagrangeHost.Allocation.row()]} | {:error, String.t()}
  def allocation(config, root, dirs \\ LagrangeHost.Playbook.package_dirs()) do
    case var(inventory_vars(Path.expand(config.inventory, root)), "lagrange_tenants") do
      nil ->
        {:ok, []}

      tenants when is_list(tenants) ->
        with {:ok, rows} <- LagrangeHost.Allocation.rows(tenants),
             {:ok, parts} <- LagrangeHost.Edge.parts(dirs),
             :ok <- LagrangeHost.Edge.check(tenants, parts),
             do: {:ok, rows}

      _ ->
        {:error, "lagrange_tenants is not a list of tenant rows"}
    end
  end

  @doc false
  @spec reserved_ports() :: [%{String.t() => term()}]
  def reserved_ports do
    Path.join(LagrangeHost.package_roles(), "platform/defaults/main.yml")
    |> YamlElixir.read_from_file!()
    |> Map.fetch!("lagrange_host_reserved_ports")
  end

  # The first port two claimants hold, naming both (`deployment/FR-206`).
  @doc false
  @spec port_overlap([LagrangeHost.Allocation.row()], [%{String.t() => term()}]) ::
          :ok | {:error, String.t()}
  def port_overlap(rows, reserved) do
    claims =
      for(row <- rows, port <- LagrangeHost.Allocation.ports(row), do: {port, row["name"]}) ++
        for %{"port" => port, "claimant" => claimant} <- reserved, do: {port, claimant}

    claims
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.sort()
    |> Enum.find_value(:ok, fn {port, names} ->
      case Enum.uniq(names) do
        [_, _ | _] = names -> {:error, "#{Enum.join(names, " and ")} both claim port #{port}"}
        _ -> nil
      end
    end)
  end

  # The rows of a loop host's `lagrange_loop_owner`, `lagrange_loop_repos` and
  # `lagrange_loop_claude_accounts` (`deployment/FR-247`, `deployment/FR-264`), with a loop
  # group that is no listed tenant's account (`deployment/FR-297`), and a loop cluster whose
  # connections fit (`deployment/FR-376`).
  @doc false
  @spec loop_rows(LagrangeHost.config(), Path.t()) ::
          {:ok, LagrangeHost.LoopRows.rows()} | {:error, String.t()}
  def loop_rows(config, root) do
    path = Path.expand(config.inventory, root)
    vars = inventory_vars(path)

    {:ok, hand, hand_file} = defined(path, "lagrange_loop_repos")

    with {:ok, repos} <-
           LagrangeHost.LoopRows.merge(
             hand || [],
             var(vars, "lagrange_platform_repos") || [],
             hand_file,
             LagrangeHost.Platform.estate_name()
           ),
         {:ok, rows} <-
           LagrangeHost.LoopRows.check(
             var(vars, "lagrange_loop_owner"),
             var(vars, "lagrange_loop_accounts"),
             repos,
             var(vars, "lagrange_loop_claude_accounts") || [],
             path
           ),
         :ok <- loop_group(var(vars, "lagrange_loop_group"), var(vars, "lagrange_tenants"), path),
         :ok <-
           serving(
             rows.repos,
             var(vars, "lagrange_loop_group"),
             var(vars, "lagrange_tenants"),
             path
           ),
         :ok <- LagrangeHost.LoopConnections.check(&var(vars, &1), path),
         :ok <-
           serve_edge(
             var(vars, "lagrange_serve_caddy_global"),
             var(vars, "lagrange_serve_static_sites"),
             Enum.filter(rows.repos, &Map.has_key?(&1, "serve")),
             path
           ),
         do: {:ok, rows}
  end

  # The Caddyfile global options of a shared edge (`deployment/FR-398`) and the static sites it shares with the serving rows (`deployment/FR-401`).
  defp serve_edge(global, static, serving, path) do
    with :ok <- LagrangeHost.ServeEdge.check_global(global),
         :ok <- LagrangeHost.ServeEdge.check_static(static, serving) do
      :ok
    else
      {:error, message} -> {:error, "#{path}: #{message}"}
    end
  end

  # A serving row's account is not the loop group, and a host whose host play owns the edge
  # and the firewall for tenants serves no loop row (`deployment/FR-345`).
  defp serving(repos, group, tenants, path) do
    group = group || loop_default("lagrange_loop_group")

    Enum.find_value(repos, :ok, fn
      %{"name" => name, "serve" => serve} ->
        user = LagrangeHost.LoopRows.serve_user(name, serve)

        cond do
          user == group ->
            {:error,
             "#{path}: row #{name} of lagrange_loop_repos serves as #{user}, which is the loop " <>
               "group; set serve.user to another account name"}

          is_list(tenants) and tenants != [] ->
            {:error,
             "#{path}: row #{name} of lagrange_loop_repos has serve, and this loop host lists " <>
               "lagrange_tenants, whose host play owns Caddy and the firewall; serve the " <>
               "staging as a tenant or drop serve"}

          true ->
            nil
        end

      _row ->
        nil
    end)
  end

  defp loop_group(group, tenants, path) when is_list(tenants) do
    group = group || loop_default("lagrange_loop_group")

    Enum.find_value(tenants, :ok, fn
      %{"name" => tenant} when is_binary(tenant) ->
        if group in [tenant, tenant <> "-ci", tenant <> "-deploy"],
          do:
            {:error,
             "#{path}: lagrange_loop_group #{group} is an account of tenant #{tenant}, and a " <>
               "served release must not join the group that writes the mirrors; rename the group"}

      _row ->
        nil
    end)
  end

  defp loop_group(_group, _tenants, _path), do: :ok

  defp loop_default(name) do
    Path.join(LagrangeHost.package_roles(), "loop_host/defaults/main.yml")
    |> YamlElixir.read_from_file!()
    |> Map.fetch!(name)
  end

  @doc false
  @spec loop_var(LagrangeHost.config(), Path.t(), String.t()) :: term()
  def loop_var(config, root, name) do
    config.inventory |> Path.expand(root) |> inventory_vars() |> var(name)
  end

  @doc "The value the inventory of `config` under `root` sets for `name`, or nil."
  @spec value(LagrangeHost.config(), Path.t(), String.t()) :: term()
  def value(config, root, name),
    do: var(inventory_vars(Path.expand(config.inventory, root)), name)

  defp var(vars, name), do: Enum.find_value(vars, &Map.get(&1, name))

  defp inventory_vars(path), do: Enum.map(sources(path), &elem(&1, 1))

  @doc """
  The value the first inventory file that sets `name` gives it, and that file: the inventory,
  else a `group_vars` file beside it; `{:ok, nil, path}` when none sets it.
  """
  @spec defined(Path.t(), String.t()) :: {:ok, term(), Path.t()}
  def defined(path, name) do
    case Enum.find(sources(path), fn {_file, vars} -> Map.has_key?(vars, name) end) do
      {file, vars} -> {:ok, vars[name], file}
      nil -> {:ok, nil, path}
    end
  end

  defp sources(path) do
    inventory =
      case read(path) do
        {:ok, inventory} ->
          [
            {path, get_in(inventory, ["all", "vars"]) || %{}},
            {path, get_in(inventory, ["all", "children", "loop", "vars"]) || %{}}
          ]

        {:error, _} ->
          []
      end

    group_vars =
      for group <- ~w(all loop),
          file <-
            Path.wildcard(Path.join(Path.dirname(path), "group_vars/#{group}/*.{yml,yaml}")),
          {:ok, %{} = vars} <- [YamlElixir.read_from_file(file)],
          do: {file, vars}

    inventory ++ group_vars
  end
end
