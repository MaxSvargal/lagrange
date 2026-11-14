defmodule Gatehouse.Bookkeeping.Forced do
  @moduledoc """
  Whether a `forced: <section>` debt row still holds (`testing/FR-1049`):
  the row's source file has a `<section> do ... end` block that names the
  module the row's target file defines, aliases expanded.
  """

  alias Gatehouse.PackageSurface

  @doc "Whether the source of `key`, a `project<TAB>source<TAB>target` row key, still forces its edge by `section`."
  @spec forced?(Path.t(), String.t(), String.t()) :: boolean()
  def forced?(root, key, section) do
    with {source, target} <- paths(root, key),
         {:ok, source_ast} <- parse(source),
         {:ok, target_ast} <- parse(target),
         [module | _] <- defined(target_ast) do
      aliases = PackageSurface.aliases(source_ast)
      module in named(source_ast, section_atom(section), aliases)
    else
      _ -> false
    end
  end

  # Section names are DSL atoms the target module already loaded; an unknown one forces nothing.
  defp section_atom(section) do
    String.to_existing_atom(section)
  rescue
    ArgumentError -> nil
  end

  defp paths(root, key) do
    case String.split(key, "\t") do
      [project, source, target] ->
        {Path.join([root, project, source]), Path.join([root, project, target])}

      [source, target] ->
        {Path.join(root, source), Path.join(root, target)}

      _ ->
        nil
    end
  end

  defp parse(path) do
    with {:ok, text} <- File.read(path),
         {:ok, ast} <- Code.string_to_quoted(text, columns: false) do
      {:ok, ast}
    else
      _ -> :error
    end
  end

  defp defined(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:defmodule, _, [{:__aliases__, _, parts} | _]} = node, acc when is_list(parts) ->
          {node, if(Enum.all?(parts, &is_atom/1), do: [Module.concat(parts) | acc], else: acc)}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp named(ast, section, aliases) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {^section, _, [[do: body]]} = node, acc ->
          {node, references(body, aliases) ++ acc}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp references(body, aliases) do
    {_, found} =
      Macro.prewalk(body, [], fn
        {:__aliases__, _, parts} = node, acc ->
          resolved = PackageSurface.resolve(parts, aliases)

          {node,
           if(Enum.all?(resolved, &is_atom/1), do: [Module.concat(resolved) | acc], else: acc)}

        node, acc ->
          {node, acc}
      end)

    found
  end
end
