defmodule Gatehouse.PackageSurface.Api.Dsl do
  @moduledoc """
  The DSL section, entity and option rows of a module's source, for
  `Gatehouse.PackageSurface.Api`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.PackageSurface

  @section [:Spark, :Dsl, :Section]
  @entity [:Spark, :Dsl, :Entity]

  @doc "The `{module, row}` pairs of the DSL sections, entities and options `ast` declares."
  def rows(ast) do
    attributes = PackageSurface.attributes(ast)
    aliases = PackageSurface.aliases(ast)

    case top_module(ast) do
      nil ->
        []

      module ->
        for struct <- structs(ast, aliases, @section),
            row <- section_rows(struct, attributes, aliases),
            do: {module, "dsl #{inspect(module)} #{row}"}
    end
  end

  defp top_module({:defmodule, _, [{:__aliases__, _, parts}, _]}) do
    if Enum.all?(parts, &is_atom/1), do: Module.concat(parts)
  end

  defp top_module({:__block__, _, [first | _]}), do: top_module(first)
  defp top_module(_ast), do: nil

  defp structs(ast, aliases, kind) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:%, _, [{:__aliases__, _, parts}, {:%{}, _, fields}]} = node, acc ->
          if PackageSurface.resolve(parts, aliases) == kind and Keyword.keyword?(fields),
            do: {node, [fields | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp section_rows(fields, attributes, aliases) do
    case fields[:name] do
      name when is_atom(name) and not is_nil(name) ->
        path = Atom.to_string(name)

        ["section #{path}"] ++
          option_rows(path, fields, attributes) ++
          Enum.flat_map(
            entities(fields[:entities], attributes, aliases),
            &entity_rows(&1, path, attributes, aliases)
          )

      _ ->
        []
    end
  end

  defp entity_rows(fields, parent, attributes, aliases) do
    case fields[:name] do
      name when is_atom(name) and not is_nil(name) ->
        path = "#{parent}.#{name}"
        nested = for {_key, list} <- List.wrap(keyword(fields[:entities])), do: list

        ["entity #{path}"] ++
          option_rows(path, fields, attributes) ++
          Enum.flat_map(nested, fn list ->
            list
            |> entities(attributes, aliases)
            |> Enum.flat_map(&entity_rows(&1, path, attributes, aliases))
          end)

      _ ->
        []
    end
  end

  defp option_rows(path, fields, attributes) do
    for {name, _opts} <- PackageSurface.schema_entries(fields[:schema] || [], attributes),
        do: "option #{path}.#{name}"
  end

  defp entities(list, attributes, aliases) do
    for ref <- List.wrap(resolve_attribute(list, attributes)),
        fields <- entity_fields(resolve_attribute(ref, attributes), aliases),
        do: fields
  end

  defp entity_fields({:%, _, [{:__aliases__, _, parts}, {:%{}, _, fields}]}, aliases) do
    if PackageSurface.resolve(parts, aliases) == @entity and Keyword.keyword?(fields),
      do: [fields],
      else: []
  end

  defp entity_fields(_other, _aliases), do: []

  defp keyword(value) when is_list(value), do: if(Keyword.keyword?(value), do: value, else: [])
  defp keyword(_value), do: []

  defp resolve_attribute({:@, _, [{name, _, context}]}, attributes) when is_atom(context),
    do: Map.get(attributes, name)

  defp resolve_attribute(value, _attributes), do: value
end
