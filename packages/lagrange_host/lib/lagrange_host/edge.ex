defmodule LagrangeHost.Edge do
  @moduledoc """
  The extensions' parts of the edge (`deployment/FR-236`, `deployment/FR-237`).

  An extension declares its part under `edge` in its `roles.exs`: `site`, a template of
  top-level site blocks, or `handle`, routes the row's own site includes; `env`, lines of
  `caddy.env`; `settings`, each value it reads from a row's `edge` and its type (`:host_name`,
  `:duration` or `{:one_of, words}`); `required`, the settings a row must set; `exclusive`, one row per
  machine; `catch_all`, a site serving every host name; `runtime_routes`, the server its
  release writes at runtime; `globals`, the global options it needs; `contract`, what it relies
  on from the tenant's release. Template paths are relative to the package's `priv/ansible`.

  A part is named by its package. A row names it in `extensions` and sets its settings under
  `edge`, keyed by the extension.
  """
  @moduledoc tier: :internal

  @fields ~w(site handle env settings required exclusive catch_all runtime_routes globals contract)a
  @row_keys ~w(name index release domains extensions serving_path routes edge)
  @host_name ~r/\A(?=.{1,253}\z)[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*\z/

  @duration ~r/\A[1-9][0-9]{0,5}(ms|s|m|h|d)\z/

  @type part :: %{optional(atom()) => term()}

  @doc """
  The edge part of each package roles directory that declares one, by package name, or the
  refusal naming the extension: a field outside the ten, a setting whose type is not
  `:host_name`, `:duration` or `{:one_of, words}`, a required setting it does not declare, and `catch_all`
  or `runtime_routes` on a part that is not `exclusive`.
  """
  @spec parts([Path.t()]) :: {:ok, %{String.t() => part()}} | {:error, String.t()}
  def parts(dirs) do
    Enum.reduce_while(dirs, {:ok, %{}}, fn dir, {:ok, acc} ->
      case LagrangeHost.Playbook.manifest(dir) do
        %{edge: %{} = part} ->
          name = package(dir)

          case check_part(name, part) do
            :ok -> {:cont, {:ok, Map.put(acc, name, part)}}
            error -> {:halt, error}
          end

        _none ->
          {:cont, {:ok, acc}}
      end
    end)
  end

  @doc """
  What the platform role renders each part from, as `extensions.yml` holds it: every field but
  the settings' types, which `check/2` reads on the controller.
  """
  @spec runtime(%{String.t() => part()}) :: %{String.t() => %{String.t() => term()}}
  def runtime(parts) do
    Map.new(parts, fn {name, part} ->
      {name,
       part
       |> Map.drop([:settings, :required])
       |> Map.new(fn {key, value} -> {to_string(key), value} end)}
    end)
  end

  @doc """
  `:ok`, or the refusal naming both, when the product registers an extension whose part writes
  runtime routes and its release is not the product's name: the release writes under the
  product's name, and the host reads the tenant's, the release, as the namespace. A tenant row
  of `rows` named `release` whose `release` is the product's name is an instance, which writes
  under its own name (`deployment/FR-2214`).
  """
  @spec namespace(String.t(), String.t(), [module()], [Path.t()], [%{String.t() => term()}]) ::
          :ok | {:error, String.t()}
  def namespace(release, name, registered, dirs, rows \\ [])
  def namespace(release, release, _registered, _dirs, _rows), do: :ok

  def namespace(release, name, registered, dirs, rows) do
    if Enum.any?(rows, &(&1["name"] == release and &1["release"] == name)),
      do: :ok,
      else: refuse_namespace(release, name, registered, dirs)
  end

  defp refuse_namespace(release, name, registered, dirs) do
    registered = Enum.map(registered, &inspect/1)

    writer =
      Enum.find_value(dirs, fn dir ->
        case LagrangeHost.Playbook.manifest(dir) do
          %{extension: ext, edge: %{runtime_routes: _}} -> if ext in registered, do: package(dir)
          _other -> nil
        end
      end)

    if writer,
      do:
        {:error,
         "the release is #{release} and the product's name is #{name}; #{writer} writes " <>
           "runtime routes under the product's name, which the host reads as the tenant's, " <>
           "so name the release #{name} in ops/host.exs or the product #{release}"},
      else: :ok
  end

  @doc "The package a roles directory belongs to, `<package>/priv/ansible/roles`."
  @spec package(Path.t()) :: String.t()
  def package(dir), do: Path.basename(Path.expand("../../..", dir))

  defp check_part(name, part) do
    settings = Map.get(part, :settings, %{})

    cond do
      (extra = Map.keys(part) -- @fields) != [] ->
        {:error,
         "#{name}'s edge part sets #{Enum.map_join(extra, ", ", &to_string/1)}; " <>
           "a part holds #{Enum.join(@fields, ", ")}"}

      (bad = Enum.reject(settings, fn {_k, type} -> type?(type) end)) != [] ->
        {setting, type} = hd(bad)

        {:error,
         "#{name}'s edge setting #{setting} has the type #{inspect(type)}; " <>
           "a setting is a :host_name, a :duration or {:one_of, words}"}

      (missing = Map.get(part, :required, []) -- Map.keys(settings)) != [] ->
        {:error,
         "#{name}'s edge part requires #{Enum.join(missing, ", ")}, which it does not declare"}

      not Map.get(part, :exclusive, false) and
          (Map.get(part, :catch_all, false) or Map.has_key?(part, :runtime_routes)) ->
        {:error,
         "#{name}'s edge part declares catch_all or runtime_routes and is not exclusive; " <>
           "a machine has one catch-all and one runtime writer at most, so set exclusive: true"}

      true ->
        :ok
    end
  end

  defp type?(:host_name), do: true
  defp type?(:duration), do: true
  defp type?({:one_of, [_ | _] = words}), do: Enum.all?(words, &is_binary/1)
  defp type?(_other), do: false

  @doc """
  `:ok`, or the refusal naming the row and the key, for declared tenant rows against the parts:
  a row key no requirement declares, `routes` that are not a list of a unique lowercase `name`,
  `hosts` of host names and a `port_offset` inside the slot (`deployment/FR-1940`), an `edge` entry
  for an extension the row does not name or that has no part, a setting the part does not
  declare, a value outside its type, a required setting left out, and a second row naming an
  exclusive part.
  """
  @spec check([%{String.t() => term()}], %{String.t() => part()}) :: :ok | {:error, String.t()}
  def check(rows, parts) do
    with :ok <- first(rows, &row_keys/1),
         :ok <- first(rows, &routes/1),
         :ok <- first(rows, &settings(&1, parts)),
         do: exclusive(rows, parts)
  end

  defp first(rows, fun), do: Enum.find_value(rows, :ok, &with(:ok <- fun.(&1), do: nil))

  defp row_keys(row) do
    case Map.keys(row) -- @row_keys do
      [] ->
        :ok

      [key | _] ->
        {:error,
         "#{row["name"]} sets #{key}, which no requirement declares; " <>
           "a row holds #{Enum.join(@row_keys, ", ")}, and Caddy text lives in an extension's edge part"}
    end
  end

  defp routes(%{"routes" => routes} = row) do
    offsets = 0..(LagrangeHost.Allocation.slot_width() - 1)//1

    cond do
      not is_list(routes) or routes == [] ->
        {:error,
         "#{row["name"]} sets routes to #{inspect(routes)}; routes are a list of one route or more"}

      bad = Enum.find(routes, &(not route?(&1, offsets))) ->
        {:error,
         "#{row["name"]} sets the route #{inspect(bad)}; a route holds a name (a lowercase word), " <>
           "hosts (#{describe(:host_name)}, one or more) and a port_offset from #{offsets.first} to #{offsets.last}"}

      (twice = Enum.map(routes, & &1["name"]) |> then(&(&1 -- Enum.uniq(&1)))) != [] ->
        {:error, "#{row["name"]} names the route #{hd(twice)} twice"}

      true ->
        :ok
    end
  end

  defp routes(_row), do: :ok

  defp route?(
         %{"name" => name, "hosts" => [_ | _] = hosts, "port_offset" => offset} = route,
         offsets
       ),
       do:
         map_size(route) == 3 and is_binary(name) and Regex.match?(~r/\A[a-z][a-z0-9_]*\z/, name) and
           Enum.all?(hosts, &valid?(:host_name, &1)) and offset in offsets

  defp route?(_route, _offsets), do: false

  defp settings(row, parts) do
    name = row["name"]
    edge = Map.get(row, "edge") || %{}
    named = Map.get(row, "extensions") || []

    unnamed =
      Enum.find_value(Enum.sort(edge), fn {ext, _} ->
        cond do
          ext not in named ->
            "#{name}'s edge sets #{ext}, which its extensions do not name"

          not Map.has_key?(parts, ext) or Map.get(parts[ext], :settings, %{}) == %{} ->
            "#{name}'s edge sets #{ext}, which declares no edge setting"

          true ->
            nil
        end
      end)

    case unnamed do
      nil ->
        named
        |> Enum.filter(&Map.has_key?(parts, &1))
        |> Enum.find_value(
          :ok,
          &with(:ok <- part_settings(name, &1, parts[&1], edge[&1] || %{}), do: nil)
        )

      message ->
        {:error, message}
    end
  end

  defp part_settings(name, ext, part, values) do
    declared = Map.get(part, :settings, %{})

    Enum.find_value(Enum.sort(values), fn {key, value} ->
      case declared do
        %{^key => type} ->
          unless valid?(type, value),
            do:
              {:error,
               "#{name}'s edge sets #{ext}.#{key} to #{inspect(value)}, which is not #{describe(type)}"}

        _ ->
          {:error,
           "#{name}'s edge sets #{ext}.#{key}, which #{ext} does not declare " <>
             "(it declares #{declared |> Map.keys() |> Enum.sort() |> Enum.join(", ")})"}
      end
    end) ||
      case Enum.reject(Map.get(part, :required, []), &Map.has_key?(values, &1)) do
        [] ->
          :ok

        [key | _] ->
          {:error,
           "#{name}'s edge leaves out #{ext}.#{key}, which #{ext} requires (#{describe(declared[key])})"}
      end
  end

  defp valid?(:host_name, value), do: is_binary(value) and Regex.match?(@host_name, value)
  defp valid?(:duration, value), do: is_binary(value) and Regex.match?(@duration, value)
  defp valid?({:one_of, words}, value), do: value in words

  defp describe(:host_name), do: "a host_name, a DNS name"
  defp describe(:duration), do: "a duration, digits and one of ms, s, m, h, d"
  defp describe({:one_of, words}), do: "one_of #{Enum.join(words, ", ")}"

  defp exclusive(rows, parts) do
    parts
    |> Enum.filter(fn {_ext, part} -> Map.get(part, :exclusive, false) end)
    |> Enum.sort()
    |> Enum.find_value(:ok, fn {ext, _part} ->
      case for(row <- rows, ext in (Map.get(row, "extensions") || []), do: row["name"]) do
        [_, _ | _] = names ->
          {:error,
           "#{Enum.join(names, " and ")} both name #{ext}, which one row per machine may hold"}

        _ ->
          nil
      end
    end)
  end

  @doc """
  The machine ports the exclusive parts' contracts hold, as `port_overlap/2` claims, each
  claimed by the row naming the part. A part more than one row may name relies on a machine
  service, whose port is reserved already.
  """
  @spec contract_ports([%{String.t() => term()}], %{String.t() => part()}) :: [
          %{String.t() => term()}
        ]
  def contract_ports(rows, parts) do
    for row <- rows,
        ext <- Map.get(row, "extensions") || [],
        %{exclusive: true} = part <- [Map.get(parts, ext)],
        {key, port} <- Enum.sort(Map.get(part, :contract, %{})),
        String.ends_with?(key, "_port") and is_integer(port),
        do: %{"port" => port, "claimant" => "#{row["name"]}'s #{ext} #{key}"}
  end
end
