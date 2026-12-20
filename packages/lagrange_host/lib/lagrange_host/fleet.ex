defmodule LagrangeHost.Fleet do
  @moduledoc """
  The fleet file and what each host takes from it (`deployment/FR-478`): `%{hosts: [row]}`, each
  row a host's `name`, `ssh` (`owner@address`), `role` (`:loop`, `:check` or both), `products`,
  `dir`, and the public keys `host_key` and `fleet_key`. `primary` names the git primary, a loop
  row, else the first loop row (`deployment/FR-2042`). A product's chain starts at the primary
  when it holds the product, then its other hosts in row order; every later host is a forward
  target (`targets`, its head's mirror and its forwarders). `claim_remotes` is that head's mirror,
  the `server` remote for `refs/claims/*` and `refs/ids/*`; the head is its peer and admits its
  fleet key (`deployment/FR-2303`). A loop host routes heavy runs to each check host holding one of
  its products, named in `check_hosts` with the fleet key (`deployment/FR-1676`); a row of both
  roles routes to its own seats first and admits its own key (`deployment/FR-2201`); a row's
  `checks` keeps its routes to those check hosts alone, and a row of any role with `checks` is a
  client of each (`deployment/FR-2307`); it needs a `fleet_key` and names check hosts only. A check
  row with `fallback: true` comes last among a host's seats, marked so the route takes it only when
  no other seat has room (testing/FR-9184).
  `workstations`, each a `name` and a public `key`, are authorized on every check host
  (`deployment/FR-484`).
  """

  @roles [:loop, :check]
  @key "/etc/lagrange/fleet.key"
  @git_shell ~s(restrict,command="git-shell -c \\"$SSH_ORIGINAL_COMMAND\\"")
  @forward_fields ~w(forward forward_key forward_hold forward_from)

  @type row :: %{required(:name) => String.t(), optional(atom()) => term()}
  @type t :: %{hosts: [row()], path: Path.t()}
  @type derived :: %{
          name: String.t(),
          primary: boolean(),
          products: [String.t()],
          claim_remotes: %{String.t() => String.t()},
          targets: %{String.t() => %{String.t() => String.t() | [String.t()]}},
          forwards: %{String.t() => String.t()},
          forward_holds: %{String.t() => boolean()},
          authorized: [String.t()],
          peers: [String.t()],
          addresses: [String.t()],
          known_hosts: [String.t()],
          check_hosts: [%{String.t() => String.t() | [String.t()]}],
          seats: String.t() | nil
        }

  @doc """
  The extra variables of host `name`'s converge, read from its loaded `inventory`, when
  `config` names a fleet (`deployment/FR-479`): `lagrange_fleet` with the derived values, and
  `lagrange_loop_repos` with the fleet's forward in each row of a product this host holds
  (`forward_rows/2`). Nil without a fleet. A row whose own `forward` names a host of the fleet
  is refused: only the fleet forwards between its hosts (`deployment/FR-2045`).
  """
  @spec vars(LagrangeHost.config(), Path.t(), LagrangeHost.Inventory.t(), String.t()) ::
          {:ok, map() | nil} | {:error, String.t()}
  def vars(%{fleet: nil}, _root, _inventory, _name), do: {:ok, nil}

  def vars(config, root, inventory, name) do
    path = Path.expand(config.fleet, root)
    hand = LagrangeHost.Inventory.get(inventory, "lagrange_loop_check_hosts")

    with :ok <- no_hand_rows(hand, path),
         {:ok, fleet} <- read(path),
         {:ok, derived} <- derive(fleet, name, gate_keys(inventory)),
         {:ok, rows} <- LagrangeHost.Inventory.loop_rows(inventory),
         :ok <- no_hand_forward(rows.repos, fleet) do
      {:ok,
       %{
         "lagrange_fleet" => Map.new(derived, fn {k, v} -> {to_string(k), v} end),
         "lagrange_loop_repos" => forward_rows(derived, rows.repos)
       }}
    end
  end

  @doc """
  `rows` with the fleet's forward in each row of a product this host holds in the fleet
  (`deployment/FR-2302`): the derived next holder's url, the fleet key and `forward_hold`, false
  when the next holder is a check host, which takes every head, main included
  (`deployment/FR-1529`), and `forward_from`, this host, the push option the target's mirror
  admits (`deployment/FR-2043`). The fleet is the one source of such a row's forward: a row's
  own `forward` is replaced, and dropped where the chain ends here, so the mirror forwards to
  exactly the fleet's next holder. A row of a product the fleet does not place here keeps its own.
  """
  @spec forward_rows(derived(), [map()]) :: [map()]
  def forward_rows(derived, rows) do
    for row <- rows do
      case derived.forwards[row["name"]] do
        url when is_binary(url) ->
          row
          |> Map.drop(@forward_fields)
          |> Map.merge(%{
            "forward" => url,
            "forward_key" => @key,
            "forward_hold" => Map.get(derived.forward_holds, row["name"], true),
            "forward_from" => derived.name
          })

        nil ->
          if row["name"] in Map.get(derived, :products, []),
            do: Map.drop(row, @forward_fields),
            else: row
      end
    end
  end

  defp no_hand_forward(rows, fleet) do
    addresses = Enum.map(fleet.hosts, &address/1)

    case Enum.find(rows, &(url_host(&1["forward"]) in addresses)) do
      nil ->
        :ok

      row ->
        {:error,
         "the lagrange_loop_repos row #{inspect(row["name"])} forwards by hand to #{row["forward"]}, " <>
           "a host of the fleet #{fleet.path}, which derives every forward between its hosts; remove the row's forward"}
    end
  end

  defp url_host(url) when is_binary(url) do
    case Regex.run(~r{\A(?:ssh://)?(?:[^@/]+@)?([^:/]+)[:/]}, url) do
      [_, host] -> host
      nil -> nil
    end
  end

  defp url_host(_url), do: nil

  defp no_hand_rows(hand, _path) when hand in [nil, []], do: :ok

  defp no_hand_rows(_hand, path),
    do:
      {:error,
       "the inventory sets lagrange_loop_check_hosts, and the fleet #{path} derives them; remove the rows"}

  @doc "The fleet at `path`, or the first refusal naming the file and the row."
  @spec read(Path.t()) :: {:ok, t()} | {:error, String.t()}
  def read(path) do
    with {:ok, data} <- eval(path),
         {:ok, hosts} <- hosts(data, path),
         :ok <- unique(hosts, path),
         :ok <- routing(hosts, path),
         :ok <- primary_row(data[:primary], hosts, path) do
      {:ok, Map.merge(data, %{hosts: hosts, path: path})}
    end
  end

  # A row with `checks:` routes to those check hosts, so each must be one and the row
  # needs the recorded fleet key they authorize (`deployment/FR-2307`).
  defp routing(hosts, path) do
    Enum.find_value(hosts, :ok, fn row ->
      case row[:checks] || [] do
        [] -> nil
        names -> routing_row(row, names, hosts, path)
      end
    end)
  end

  defp routing_row(row, names, hosts, path) do
    bad =
      Enum.find(names, fn n -> not Enum.any?(hosts, &(&1.name == n and role?(&1, :check))) end)

    cond do
      bad ->
        {:error,
         "#{path}: row #{inspect(row.name)} routes to #{inspect(bad)} in `checks`, which is no check host of the fleet"}

      not is_binary(row[:fleet_key]) ->
        {:error,
         "#{path}: row #{inspect(row.name)} has `checks` and no `fleet_key`; record it with `mix host.fleet add`"}

      true ->
        nil
    end
  end

  defp primary_row(nil, _hosts, _path), do: :ok

  defp primary_row(name, hosts, path) do
    row = Enum.find(hosts, &(&1.name == name))

    cond do
      row && role?(row, :loop) ->
        :ok

      is_nil(row) ->
        {:error, "#{path}: `primary` names #{inspect(name)}, which no row is"}

      true ->
        {:error,
         "#{path}: `primary` names #{inspect(name)}, a check host; the primary is a loop row"}
    end
  end

  @doc "The git primary's row: the one `primary` names, else the first loop row, else nil."
  @spec primary(t()) :: row() | nil
  def primary(fleet) do
    case fleet[:primary] do
      nil -> Enum.find(fleet.hosts, &role?(&1, :loop))
      name -> host(fleet, name)
    end
  end

  defp eval(path) do
    if File.regular?(path) do
      case LagrangeHost.data!(path) do
        %{} = data -> {:ok, data}
        _ -> {:error, "#{path}: a fleet file is a map with `hosts:`"}
      end
    else
      {:error, "#{path}: no fleet file there"}
    end
  end

  defp hosts(%{hosts: hosts}, path) when is_list(hosts) do
    Enum.reduce_while(Enum.with_index(hosts, 1), {:ok, []}, fn {row, index}, {:ok, acc} ->
      case row(row) do
        :ok -> {:cont, {:ok, acc ++ [Map.put_new(row, :products, [])]}}
        {:error, what} -> {:halt, {:error, "#{path}: row #{label(row, index)} #{what}"}}
      end
    end)
  end

  defp hosts(_data, path), do: {:error, "#{path}: a fleet file is a map with `hosts:`"}

  defp row(%{name: name} = row) when is_binary(name) and name != "" do
    cond do
      not match?(<<_, _::binary>>, row[:ssh]) or not String.contains?(row[:ssh], "@") ->
        {:error, "has no `ssh` of the form owner@address"}

      roles(row) == [] or roles(row) -- @roles != [] ->
        {:error, "has role #{inspect(row[:role])}; a role is :loop, :check or [:loop, :check]"}

      not (is_list(row[:products] || []) and Enum.all?(row[:products] || [], &is_binary/1)) ->
        {:error, "has `products` that are not a list of names"}

      not (is_list(row[:checks] || []) and Enum.all?(row[:checks] || [], &is_binary/1)) ->
        {:error, "has `checks` that are not a list of names"}

      true ->
        :ok
    end
  end

  defp row(_row), do: {:error, "has no `name`"}

  @doc "Whether `row` holds `role`: its `role` is that atom or a list naming it."
  @spec role?(row(), :loop | :check) :: boolean()
  def role?(row, role), do: role in roles(row)

  defp roles(%{role: role}) when is_atom(role) and not is_nil(role), do: [role]
  defp roles(%{role: roles}) when is_list(roles), do: Enum.uniq(roles)
  defp roles(_row), do: []

  defp label(%{name: name}, _index) when is_binary(name), do: inspect(name)
  defp label(_row, index), do: "number #{index}"

  defp unique(hosts, path) do
    case hosts |> Enum.frequencies_by(& &1.name) |> Enum.find(fn {_, n} -> n > 1 end) do
      nil -> :ok
      {name, _} -> {:error, "#{path}: row #{inspect(name)} is named twice"}
    end
  end

  @doc "The row named `name`, or nil."
  @spec host(t(), String.t()) :: row() | nil
  def host(fleet, name), do: Enum.find(fleet.hosts, &(&1.name == name))

  @doc """
  The values host `name` takes from `fleet`. A key of `gate_keys`, the host's
  `lagrange_loop_gate_clients`, is left out of `authorized`: that block admits it with restrict.
  """
  @spec derive(t(), String.t(), [String.t()]) :: {:ok, derived()} | {:error, String.t()}
  def derive(fleet, name, gate_keys \\ []) do
    case host(fleet, name) do
      nil ->
        {:error, "#{fleet.path} names no host #{inspect(name)}; add it with `mix host.fleet add`"}

      me ->
        behind = for p <- me.products, head(fleet, p) != me, do: {p, head(fleet, p)}
        next = Enum.map(successors(fleet, me), &elem(&1, 1))
        targets = Enum.uniq(next ++ seats_of(fleet, me) ++ Enum.map(behind, &elem(&1, 1)))

        {:ok,
         %{
           name: me.name,
           primary: Enum.all?(me.products, &(head(fleet, &1) == me)),
           products: me.products,
           claim_remotes:
             Map.new(behind, fn {product, head} -> {product, url(head, product)} end),
           targets:
             Map.new(behind, fn {product, head} ->
               from = Enum.map(forwarders(fleet, me, product), & &1.name)
               {product, %{"primary" => url(head, product), "from" => from}}
             end),
           forwards:
             Map.new(successors(fleet, me), fn {product, to} -> {product, url(to, product)} end),
           forward_holds:
             Map.new(successors(fleet, me), fn {product, to} ->
               {product, not role?(to, :check)}
             end),
           authorized: authorized(fleet, me, Enum.map(gate_keys, &key_body/1)),
           peers: Enum.map(targets, &address/1),
           addresses: Enum.map(fleet.hosts, &address/1),
           known_hosts:
             for(%{host_key: key} = to <- targets, is_binary(key), do: "#{address(to)} #{key}"),
           seats: seats(fleet, me),
           check_hosts: check_hosts(fleet, me)
         }}
    end
  end

  @doc "The hosts sharing a product with `row`, `row` left out."
  @spec sharing(t(), row()) :: [row()]
  def sharing(fleet, row),
    do: Enum.filter(fleet.hosts, &(&1.name != row.name and shared(&1, row) != []))

  defp successors(fleet, me) do
    for product <- me.products,
        next = next(fleet, me, product),
        do: {product, next}
  end

  defp chain(fleet, product) do
    holders = Enum.filter(fleet.hosts, &(product in &1.products))
    primary = primary(fleet)
    if primary in holders, do: [primary | holders -- [primary]], else: holders
  end

  defp head(fleet, product), do: hd(chain(fleet, product))

  defp next(fleet, me, product) do
    fleet
    |> chain(product)
    |> Enum.drop_while(&(&1.name != me.name))
    |> Enum.at(1)
  end

  defp seats_of(fleet, me) do
    names = Map.get(me, :checks)

    if is_list(names) or role?(me, :loop) do
      checks =
        Enum.filter(
          fleet.hosts,
          &(role?(&1, :check) and &1.name != me.name and shared(&1, me) != [] and
              (is_nil(names) or &1.name in names))
        )

      checks = Enum.sort_by(checks, &fallback?/1)

      if role?(me, :check) and (is_nil(names) or me.name in names) and shared(me, me) != [],
        do: [me | checks],
        else: checks
    else
      []
    end
  end

  defp forwarders(fleet, me, product),
    do:
      Enum.filter(
        fleet.hosts,
        &(next(fleet, &1, product) == me or
            (&1 != me and product in &1.products and me in seats_of(fleet, &1)))
      )

  defp clients(fleet, me) do
    forwarders =
      Enum.filter(fleet.hosts, &Enum.any?(me.products, fn p -> next(fleet, &1, p) == me end))

    routers = Enum.filter(fleet.hosts, &(me in seats_of(fleet, &1)))
    claimants = for p <- me.products, head(fleet, p) == me, h <- chain(fleet, p), h != me, do: h
    Enum.filter(fleet.hosts, &(&1 in forwarders or &1 in routers or &1 in claimants))
  end

  defp authorized(fleet, me, gate_keys) do
    hosts =
      for %{fleet_key: key} = client <- clients(fleet, me),
          is_binary(key),
          key_body(key) not in gate_keys,
          do: {prefix(fleet, me, client), key}

    (hosts ++ workstations(fleet, me))
    |> Enum.uniq_by(fn {_, key} -> key_body(key) end)
    |> Enum.map(fn {prefix, key} -> "#{prefix} #{key}" end)
  end

  defp prefix(fleet, me, client) do
    if role?(me, :loop) and me not in seats_of(fleet, client) and
         not fallback_seat?(fleet, me, client),
       do: @git_shell,
       else: "restrict"
  end

  defp fallback_seat?(fleet, me, client), do: fallback?(client) and client in seats_of(fleet, me)

  defp gate_keys(inventory) do
    for %{"key" => key} <-
          LagrangeHost.Inventory.get(inventory, "lagrange_loop_gate_clients") || [],
        is_binary(key),
        do: key
  end

  defp key_body(key), do: key |> String.split() |> Enum.take(2)

  defp check_hosts(fleet, me),
    do:
      for(
        c <- seats_of(fleet, me),
        do:
          Map.merge(
            %{"host" => c.ssh, "repos" => shared(c, me), "key" => @key},
            Map.new(flag(c, "fallback"))
          )
      )

  defp seats(fleet, me) do
    case seats_of(fleet, me) do
      [] ->
        nil

      checks ->
        seats_text(checks, me.products)
    end
  end

  # testing/FR-9184: a check row with `fallback: true` is asked last, only when no other seat has room.
  defp fallback?(row), do: Map.get(row, :fallback) == true

  defp flag(row, key), do: if(fallback?(row), do: [{key, true}], else: [])

  @doc "A workstation's seats file: every check host of `fleet` for each product it holds (`deployment/FR-484`)."
  @spec workstation_seats(t()) :: String.t()
  def workstation_seats(fleet) do
    checks = Enum.filter(fleet.hosts, &role?(&1, :check))
    seats_text(checks, Enum.uniq(Enum.flat_map(checks, & &1.products)))
  end

  defp seats_text(checks, products) do
    rows =
      for product <- products,
          holders = Enum.filter(checks, &(product in &1.products)),
          holders != [],
          do:
            {product,
             for(
               c <- holders,
               do: {c.name, [host: c.ssh, remote: url(c, product)] ++ flag(c, :fallback)}
             )}

    inspect(rows, pretty: true, limit: :infinity) <> "\n"
  end

  defp workstations(fleet, me) do
    if role?(me, :check),
      do:
        for(
          %{key: key} <- Map.get(fleet, :workstations, []),
          is_binary(key),
          do: {"restrict", key}
        ),
      else: []
  end

  defp shared(a, b), do: Enum.filter(a.products, &(&1 in b.products))

  @doc "The ssh url of `product`'s mirror on `row`."
  @spec url(row(), String.t()) :: String.t()
  def url(row, product) do
    root = LagrangeHost.RoleDefaults.fetch!("loop_host", "lagrange_loop_mirror_root")
    "#{row.ssh}:#{root}/#{product}.git"
  end

  defp address(row), do: row.ssh |> String.split("@") |> List.last()
end
