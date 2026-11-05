defmodule Lagrange.Engine.Prompt.DataClass do
  @moduledoc """
  The data classes a template renders (`model-access/FR-064`). A role
  call's variable may name its source: a resource, whose fields a path
  such as `counterparty.phone` reaches, or `{Resource, :attribute}`. An
  attribute marked `sensitive?` is `:personal`. A variable with no source
  has no class.

  A path that names no attribute (the whole record, a dynamic key) carries
  every class the resource holds.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Prompt.Template

  @type source :: module() | {module(), atom()}

  @doc """
  Each variable path `template` renders whose class `sends` does not list,
  as `{path, class}`, in template order. `sources` maps a variable name to
  its source.
  """
  @spec unsent(Template.t(), %{optional(String.t()) => source()}, [atom()]) ::
          [{String.t(), atom()}]
  def unsent(_template, sources, _sends) when map_size(sources) == 0, do: []

  def unsent(template, sources, sends) do
    sources = loop_sources(template, sources)

    for {name, [root | path]} <- Template.paths(template),
        source = Map.get(sources, root),
        class <- classes(source, path),
        class not in sends,
        uniq: true,
        do: {name, class}
  end

  defp class(resource, attribute) do
    case Ash.Resource.Info.attribute(resource, attribute) do
      %{sensitive?: true} -> :personal
      _other -> nil
    end
  end

  defp loop_sources(template, sources) do
    template
    |> Template.loops()
    |> Enum.reduce(sources, fn {variable, walked}, acc ->
      case Map.fetch(acc, walked) do
        {:ok, source} -> Map.put(acc, variable, source)
        :error -> acc
      end
    end)
  end

  defp classes({resource, attribute}, _path), do: List.wrap(class(resource, attribute))

  defp classes(resource, [field | _rest]) when is_binary(field),
    do: field_classes(resource, field)

  defp classes(resource, _whole_or_dynamic), do: every_class(resource)

  defp field_classes(resource, field) do
    case Enum.find(Ash.Resource.Info.attributes(resource), &(Atom.to_string(&1.name) == field)) do
      nil -> []
      attribute -> List.wrap(class(resource, attribute.name))
    end
  end

  defp every_class(resource) do
    resource
    |> Ash.Resource.Info.attributes()
    |> Enum.flat_map(&List.wrap(class(resource, &1.name)))
    |> Enum.uniq()
  end
end
