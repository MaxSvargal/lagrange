defmodule LagrangeHost.Fleet do
  @moduledoc """
  The fleet file and what each host takes from it (`deployment/FR-478`): `%{hosts: [row]}`,
  each row a host's `name`, `ssh` (`owner@address`), `role` (`:loop` or `:check`), `products`,
  `dir`, and the recorded public keys `host_key` and `fleet_key`. A product's hosts in row
  order form its forward chain; a loop host routes heavy runs to each check host holding one
  of its products.
  """

  @roles [:loop, :check]
  @mirror_root "/srv/git"
  @git_shell ~s(restrict,command="git-shell -c \\"$SSH_ORIGINAL_COMMAND\\"")

  @type row :: %{required(:name) => String.t(), optional(atom()) => term()}
  @type t :: %{hosts: [row()], path: Path.t()}
  @type derived :: %{
          forwards: %{String.t() => String.t()},
          authorized: [String.t()],
          peers: [String.t()],
          known_hosts: [String.t()],
          seats: String.t() | nil
        }

  @doc "The fleet at `path`, or the first refusal naming the file and the row."
  @spec read(Path.t()) :: {:ok, t()} | {:error, String.t()}
  def read(path) do
    with {:ok, data} <- eval(path),
         {:ok, hosts} <- hosts(data, path),
         :ok <- unique(hosts, path) do
      {:ok, Map.merge(data, %{hosts: hosts, path: path})}
    end
  end

  defp eval(path) do
    if File.regular?(path) do
      case Code.eval_file(path) do
        {%{} = data, _} -> {:ok, data}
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

      row[:role] not in @roles ->
        {:error, "has role #{inspect(row[:role])}; a role is :loop or :check"}

      not (is_list(row[:products] || []) and Enum.all?(row[:products] || [], &is_binary/1)) ->
        {:error, "has `products` that are not a list of names"}

      true ->
        :ok
    end
  end

  defp row(_row), do: {:error, "has no `name`"}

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

  @doc "The values host `name` takes from `fleet`."
  @spec derive(t(), String.t()) :: {:ok, derived()} | {:error, String.t()}
  def derive(fleet, name) do
    case host(fleet, name) do
      nil ->
        {:error, "#{fleet.path} names no host #{inspect(name)}; add it with `mix host.fleet add`"}

      me ->
        targets = Enum.uniq(Enum.map(successors(fleet, me), &elem(&1, 1)) ++ seats_of(fleet, me))

        {:ok,
         %{
           forwards:
             Map.new(successors(fleet, me), fn {product, to} -> {product, url(to, product)} end),
           authorized: authorized(fleet, me),
           peers: Enum.map(targets, &address/1),
           known_hosts:
             for(%{host_key: key} = to <- targets, is_binary(key), do: "#{address(to)} #{key}"),
           seats: seats(fleet, me)
         }}
    end
  end

  @doc "The hosts sharing a product with `row`, `row` left out."
  @spec sharing(t(), row()) :: [row()]
  def sharing(fleet, row),
    do: Enum.filter(fleet.hosts, &(&1.name != row.name and shared(&1, row) != []))

  defp successors(fleet, me) do
    for product <- me.products,
        next = next(fleet.hosts, me, product),
        do: {product, next}
  end

  defp next(hosts, me, product) do
    hosts
    |> Enum.filter(&(product in &1.products))
    |> Enum.drop_while(&(&1.name != me.name))
    |> Enum.at(1)
  end

  defp seats_of(_fleet, %{role: :check}), do: []

  defp seats_of(fleet, me),
    do: Enum.filter(fleet.hosts, &(&1.role == :check and shared(&1, me) != []))

  defp clients(fleet, me) do
    forwarders =
      Enum.filter(
        fleet.hosts,
        &Enum.any?(me.products, fn p -> next(fleet.hosts, &1, p) == me end)
      )

    routers = Enum.filter(fleet.hosts, &(me in seats_of(fleet, &1)))
    Enum.filter(fleet.hosts, &(&1 in forwarders or &1 in routers))
  end

  defp authorized(fleet, me) do
    prefix = if me.role == :check, do: "restrict", else: @git_shell
    for %{fleet_key: key} <- clients(fleet, me), is_binary(key), do: "#{prefix} #{key}"
  end

  defp seats(_fleet, %{role: :check}), do: nil

  defp seats(fleet, me) do
    case seats_of(fleet, me) do
      [] ->
        nil

      checks ->
        rows =
          for product <- me.products,
              holders = Enum.filter(checks, &(product in &1.products)),
              holders != [],
              do:
                {product, for(c <- holders, do: {c.name, [host: c.ssh, remote: url(c, product)]})}

        inspect(rows, pretty: true, limit: :infinity) <> "\n"
    end
  end

  defp shared(a, b), do: Enum.filter(a.products, &(&1 in b.products))

  defp url(row, product), do: "#{row.ssh}:#{@mirror_root}/#{product}.git"

  defp address(row), do: row.ssh |> String.split("@") |> List.last()
end
