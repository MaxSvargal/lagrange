defmodule Gatehouse.Maintain.Delete do
  @moduledoc """
  The dead functions of a maintenance pass and their mechanical deletion:
  every clause of the function with its `@doc`, `@spec` and `@impl`, and its
  `dead` row in the package's `surface.baseline` (`testing/FR-302`).
  With no product checkout read, nothing is dead: a product may call a
  function no row of the tree records (`platform/FR-145`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.Graph.References
  alias Gatehouse.PackageSurface

  @type function_ref :: %{
          package: Path.t(),
          path: Path.t(),
          module: module(),
          name: atom(),
          arity: non_neg_integer()
        }

  @attributes [:doc, :spec, :impl, :deprecated]

  @doc "Each function `package_surface` classes `dead` under `root`, with its file."
  @spec dead(Path.t()) :: [function_ref()]
  def dead(root) do
    for {package, uses} <- PackageSurface.contexts(root),
        uses.products != nil,
        files = PackageSurface.lib_files(package),
        {{module, name, arity}, %{class: :dead, hidden?: false}} <-
          Enum.sort(PackageSurface.classes(package, uses)),
        path <- Enum.take(Enum.filter(files, &Map.has_key?(References.tiers(&1), module)), 1),
        do: %{package: package, path: path, module: module, name: name, arity: arity}
  end

  @doc "Deletes `function` from its file and its row from the package's baseline."
  @spec apply(Path.t(), function_ref()) :: :ok | {:error, String.t()}
  def apply(root, function) do
    path = Path.expand(function.path, root)

    case delete(File.read!(path), function.module, function.name, function.arity) do
      {:ok, source} ->
        File.write!(path, source)
        drop_row(Path.expand(function.package, root), function)

      :error ->
        {:error, "no definition of it in #{function.path}"}
    end
  end

  @doc "`source` without `module`'s `name/arity` and the attributes just above it."
  @spec delete(String.t(), module(), atom(), non_neg_integer()) :: {:ok, String.t()} | :error
  def delete(source, module, name, arity) do
    lines = String.split(source, "\n")
    ast = Code.string_to_quoted!(source, token_metadata: true, columns: true)

    case ranges(ast, [], Module.split(module), name, arity) do
      [] -> :error
      ranges -> {:ok, lines |> drop(ranges) |> Enum.join("\n")}
    end
  end

  defp ranges(
         {:defmodule, meta, [{:__aliases__, _, parts}, [{_do, body}]]},
         prefix,
         target,
         name,
         arity
       ) do
    full = prefix ++ Enum.map(parts, &Atom.to_string/1)

    if full == target,
      do: body |> statements() |> definitions(meta[:end][:line], name, arity),
      else: body |> statements() |> Enum.flat_map(&ranges(&1, full, target, name, arity))
  end

  defp ranges({:__block__, _, statements}, prefix, target, name, arity),
    do: Enum.flat_map(statements, &ranges(&1, prefix, target, name, arity))

  defp ranges(_other, _prefix, _target, _name, _arity), do: []

  defp statements({:__block__, _, statements}), do: statements
  defp statements(statement), do: [statement]

  defp definitions(statements, end_line, name, arity) do
    starts = Enum.map(statements, &line/1) ++ [end_line]
    indexed = Enum.with_index(statements)

    for {statement, index} <- indexed, clause?(statement, name, arity) do
      first = index - length(attributes_above(statements, index, name))
      {Enum.at(starts, first), Enum.at(starts, index + 1) - 1}
    end
  end

  defp attributes_above(statements, index, name) do
    statements
    |> Enum.take(index)
    |> Enum.reverse()
    |> Enum.take_while(&attribute_of?(&1, name))
  end

  defp attribute_of?({:@, _, [{:spec, _, [spec]}]}, name), do: spec_name(spec) == name
  defp attribute_of?({:@, _, [{attribute, _, _}]}, _name), do: attribute in @attributes
  defp attribute_of?(_statement, _name), do: false

  defp spec_name({:"::", _, [{:when, _, [head | _]} | _]}), do: spec_name({:"::", [], [head]})
  defp spec_name({:"::", _, [{name, _, _} | _]}), do: name
  defp spec_name({:when, _, [spec | _]}), do: spec_name(spec)
  defp spec_name(_spec), do: nil

  defp clause?({kind, _, [head | _]}, name, arity) when kind in [:def, :defdelegate] do
    case head do
      {:when, _, [{^name, _, args} | _]} -> length(List.wrap(args)) == arity
      {^name, _, args} when is_list(args) or is_atom(args) -> length(List.wrap(args)) == arity
      _other -> false
    end
  end

  defp clause?(_statement, _name, _arity), do: false

  defp line({_, meta, _}) when is_list(meta), do: meta[:line]
  defp line(_literal), do: nil

  defp drop(lines, ranges) do
    doomed =
      ranges
      |> Enum.flat_map(fn {first, last} -> first..trim(lines, first, last)//1 end)
      |> MapSet.new()

    lines
    |> Enum.with_index(1)
    |> Enum.reject(fn {_line, n} -> n in doomed end)
    |> Enum.map(&elem(&1, 0))
    |> collapse()
  end

  defp trim(lines, first, last) do
    text = Enum.at(lines, last - 1) |> String.trim()

    if last > first and (text == "" or String.starts_with?(text, "#")),
      do: trim(lines, first, last - 1),
      else: last
  end

  defp collapse(lines) do
    lines
    |> Enum.reduce([], fn line, acc ->
      blank? = String.trim(line) == ""

      case acc do
        ["" | _] when blank? -> acc
        ["" | rest] -> if String.trim(line) == "end", do: [line | rest], else: [line | acc]
        _ -> [if(blank?, do: "", else: line) | acc]
      end
    end)
    |> Enum.reverse()
  end

  defp drop_row(package, function) do
    path = Path.join(package, "surface.baseline")
    row = "dead #{inspect(function.module)}.#{function.name}/#{function.arity}"

    if File.regular?(path) do
      kept = path |> File.read!() |> String.split("\n") |> Enum.reject(&(&1 == row))
      File.write!(path, Enum.join(kept, "\n"))
    end

    :ok
  end
end
