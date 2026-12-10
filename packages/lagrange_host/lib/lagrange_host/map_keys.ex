defmodule LagrangeHost.MapKeys do
  @moduledoc """
  The keys an inventory sets for a `lagrange_` map variable, checked against the keys of its role default before
  Ansible runs (`deployment/FR-1613`). Ansible replaces a map default whole, so a renamed or dropped key is an
  undefined one in the middle of the play; a key added beside all of the default's is an extension and passes. A default whose values are all maps is a table of named rows, and its
  keys are not checked.
  """

  @doc "`:ok`, or a refusal naming each map variable of the inventory whose keys are not its default's."
  @spec check(LagrangeHost.config(), Path.t(), [Path.t()], String.t() | nil) ::
          :ok | {:error, String.t()}
  def check(config, root, dirs, host \\ nil) do
    defaults = defaults(dirs)

    findings =
      for {file, vars} <- sources(Path.expand(config.inventory, root), host),
          {name, %{} = value} <- vars,
          %{} = default <- [defaults[name]],
          finding <- [finding(name, value, default, file)],
          finding != nil,
          uniq: true,
          do: finding

    case findings do
      [] -> :ok
      findings -> {:error, Enum.join(findings, "\n")}
    end
  end

  defp defaults(dirs) do
    for dir <- dirs,
        file <- Path.wildcard(Path.join(dir, "*/defaults/main.yml")),
        {:ok, %{} = vars} <- [YamlElixir.read_from_file(file)],
        {"lagrange_" <> _ = name, %{} = map} <- vars,
        map_size(map) > 0,
        not Enum.all?(Map.values(map), &is_map/1) do
      {name, %{keys: keys(map), file: file}}
    end
    |> Enum.reverse()
    |> Map.new()
  end

  defp sources(inventory, host) do
    dir = Path.dirname(inventory)
    name = host || "*"

    own =
      case YamlElixir.read_from_file(inventory) do
        {:ok, %{} = tree} -> for vars <- groups(Map.values(tree), host), do: {inventory, vars}
        _unreadable -> []
      end

    files =
      for pattern <- [
            "group_vars/*",
            "group_vars/*/*",
            "host_vars/#{name}",
            "host_vars/#{name}/*"
          ],
          file <- Path.wildcard(Path.join(dir, pattern <> ".{yml,yaml}")),
          do: file

    own ++
      for file <- files,
          {:ok, %{} = vars} <- [YamlElixir.read_from_file(file)],
          do: {file, vars}
  end

  defp groups(groups, host) do
    Enum.flat_map(groups, fn
      %{} = group ->
        hosts = for {name, %{} = vars} <- map(group["hosts"]), host in [nil, name], do: vars
        [map(group["vars"]) | hosts] ++ groups(Map.values(map(group["children"])), host)

      _other ->
        []
    end)
  end

  defp map(%{} = map), do: map
  defp map(_other), do: %{}

  defp finding(name, value, default, file) do
    set = keys(value)

    case {set -- default.keys, default.keys -- set} do
      {_unknown, []} ->
        nil

      {unknown, missing} ->
        parts =
          Enum.map(unknown, &"unknown key #{&1} (closest: #{closest(&1, default.keys)})") ++
            Enum.map(missing, &"missing key #{&1}")

        "#{name}, set at #{file}:#{line(file, name)}, has #{Enum.join(parts, ", ")}; " <>
          "its role default in #{default.file} has #{Enum.join(default.keys, ", ")}, " <>
          "and Ansible replaces a map default whole"
    end
  end

  defp keys(map), do: map |> Map.keys() |> Enum.map(&to_string/1) |> Enum.sort()

  defp closest(key, keys), do: Enum.max_by(keys, &String.jaro_distance(&1, key))

  defp line(file, name) do
    file
    |> File.read!()
    |> String.split("\n")
    |> Enum.find_index(&Regex.match?(~r/^\s*#{Regex.escape(name)}\s*:/, &1))
    |> case do
      nil -> 1
      index -> index + 1
    end
  end
end
