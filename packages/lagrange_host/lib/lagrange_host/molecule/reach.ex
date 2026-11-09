defmodule LagrangeHost.Molecule.Reach do
  @moduledoc """
  The role directories a Molecule scenario converges (`testing/FR-1005`).

  A scenario reaches a role when any YAML file of its folder names the role
  under `roles:`, through `include_role` or `import_role`, or when a reached
  role's tasks, handlers or `meta/main.yml` do the same (`dependencies:`
  included). A role included as `"{{ item }}"` over `lagrange_role_parts.KIND`
  reaches the roles that the `parts:` of a `roles.exs` registers for KIND, as
  the kernel's `confinement` and `databases` roles include them. Any other role
  named by a template, or a file that is not readable YAML, cannot be followed,
  so the scenario then reaches every role: a key that over-reaches reruns a
  scenario, and one that under-reaches hides a failure.
  """

  @includes ["include_role", "import_role"]

  @doc """
  The role directories the scenario folder `folder` reaches, searching each
  directory of `role_roots` in order for a role's name. A name no directory
  holds is a collection role and reaches nothing here.
  """
  @spec roles(Path.t(), [Path.t()]) :: [Path.t()]
  def roles(folder, role_roots) do
    case walk(yaml_files(folder), role_roots, MapSet.new()) do
      :everything -> all(role_roots)
      {:ok, dirs} -> dirs |> MapSet.to_list() |> Enum.sort()
    end
  end

  # Every role directory under `role_roots`, a name found in an earlier directory shadowing a later one.
  defp all(role_roots) do
    role_roots
    |> Enum.flat_map(fn root ->
      for dir <- Path.wildcard(Path.join(root, "*")), File.dir?(dir), do: dir
    end)
    |> Enum.uniq_by(&Path.basename/1)
    |> Enum.sort()
  end

  # The files to read, the role directories reached so far; each reached role adds its own files.
  defp walk([], _role_roots, seen), do: {:ok, seen}

  defp walk(files, role_roots, seen) do
    with {:ok, names} <- names(files),
         {:ok, names} <- expand_parts(names, role_roots) do
      fresh =
        names
        |> Enum.flat_map(&find(&1, role_roots))
        |> Enum.reject(&MapSet.member?(seen, &1))
        |> Enum.uniq()

      walk(Enum.flat_map(fresh, &role_files/1), role_roots, Enum.into(fresh, seen))
    end
  end

  # `{:part, kind}` becomes the role names `roles.exs` registers as parts of `kind`.
  defp expand_parts(names, role_roots) do
    Enum.reduce_while(names, {:ok, []}, fn
      {:part, kind}, {:ok, acc} ->
        case parts(kind, role_roots) do
          {:ok, found} -> {:cont, {:ok, found ++ acc}}
          :error -> {:halt, :everything}
        end

      name, {:ok, acc} ->
        {:cont, {:ok, [name | acc]}}
    end)
  end

  defp parts(kind, role_roots) do
    Enum.reduce_while(role_roots, {:ok, []}, fn root, {:ok, acc} ->
      manifest = Path.join(root, "roles.exs")

      with true <- File.regular?(manifest),
           {%{} = data, _binding} <- eval(manifest) do
        {:cont, {:ok, List.wrap(get_in(data, [:parts, kind])) ++ acc}}
      else
        false -> {:cont, {:ok, acc}}
        _unreadable -> {:halt, :error}
      end
    end)
  end

  defp eval(manifest) do
    Code.eval_file(manifest)
  rescue
    _error -> :error
  end

  defp find(name, role_roots) do
    role_roots
    |> Enum.map(&Path.join(&1, name))
    |> Enum.find(&File.dir?/1)
    |> List.wrap()
  end

  defp names(files) do
    Enum.reduce_while(files, {:ok, []}, fn file, {:ok, acc} ->
      with {:ok, docs} <- YamlElixir.read_all_from_file(file),
           {:ok, found} <- literal(Enum.flat_map(docs, &collect/1)) do
        {:cont, {:ok, found ++ acc}}
      else
        _unreadable_or_templated -> {:halt, :everything}
      end
    end)
  end

  defp literal(names) do
    if Enum.any?(names, &(is_binary(&1) and String.contains?(&1, ["{{", "{%"]))),
      do: :templated,
      else: {:ok, names}
  end

  defp yaml_files(folder), do: Path.wildcard(Path.join(folder, "**/*.{yml,yaml}"))

  defp role_files(role) do
    Path.wildcard(Path.join(role, "{tasks,handlers}/**/*.{yml,yaml}")) ++
      Path.wildcard(Path.join(role, "meta/main.{yml,yaml}"))
  end

  defp collect(map) when is_map(map) do
    own =
      Enum.flat_map(map, fn
        {key, list} when key in ["roles", "dependencies"] and is_list(list) ->
          Enum.flat_map(list, &entry/1)

        {key, value} when is_binary(key) ->
          if List.last(String.split(key, ".")) in @includes,
            do: include(value, map),
            else: []

        _other ->
          []
      end)

    own ++ Enum.flat_map(Map.values(map), &collect/1)
  end

  defp collect(list) when is_list(list), do: Enum.flat_map(list, &collect/1)
  defp collect(_scalar), do: []

  defp entry(name) when is_binary(name), do: [name]
  defp entry(%{"role" => name}) when is_binary(name), do: [name]
  defp entry(%{"name" => name}) when is_binary(name), do: [name]
  defp entry(_other), do: []

  defp include(%{"name" => name}, task) when is_binary(name) do
    with true <- Regex.match?(~r/^\{\{\s*item\s*\}\}$/, name),
         loop when is_binary(loop) <- task["loop"],
         [_, kind] <- Regex.run(~r/\blagrange_role_parts\.(\w+)/, loop) do
      [{:part, kind}]
    else
      _plain -> [name]
    end
  end

  defp include(text, _task) when is_binary(text) do
    case Regex.run(~r/(?:^|\s)name=(\S+)/, text) do
      [_, name] -> [name]
      nil -> []
    end
  end

  defp include(_other, _task), do: []
end
