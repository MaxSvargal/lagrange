defmodule LagrangeGen.Encapsulated do
  @moduledoc """
  The references a product makes to a library one of its packages encapsulates
  (`platform/FR-106`): every alias in module position under `lib`, `test` and
  `config`, at the root and under `apps/*`. A package declares the libraries
  in its application env, `lagrange_encapsulates: [ExSandbox, AshSandbox]`.
  A string, a comment or a doc is not a reference.
  """

  @type use :: %{
          file: String.t(),
          line: pos_integer(),
          module: String.t(),
          package: String.t()
        }

  @globs ["lib/**/*.ex", "test/**/*.{ex,exs}", "config/**/*.exs"]
  @prefixes ["", Path.join("apps", "*")]

  @doc """
  Each reference under `root` to a module of `declared`, `%{package => [library root]}`,
  in file and line order.
  """
  @spec references(Path.t(), %{String.t() => [module()]}) :: [use()]
  def references(_root, declared) when map_size(declared) == 0, do: []

  def references(root, declared) do
    owners =
      for {package, libraries} <- declared,
          library <- libraries,
          into: %{},
          do: {inspect(library), package}

    for path <- Enum.sort(files(root)),
        {line, [library | _] = parts} <- aliases(File.read!(path)),
        package = owners[library],
        do: %{
          file: Path.relative_to(path, root),
          line: line,
          module: Enum.join(parts, "."),
          package: package
        }
  end

  @doc "The finding's sentence: the module, the package that encapsulates it and the rule."
  @spec message(use()) :: String.t()
  def message(%{module: module, package: package}),
    do: "#{module} is #{package}'s to call: reach it through the package (platform/FR-106)"

  defp files(root) do
    for prefix <- @prefixes,
        glob <- @globs,
        path <- Path.wildcard(Path.join([root, prefix, glob])),
        do: path
  end

  defp aliases(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} ->
        {_ast, found} =
          Macro.prewalk(ast, [], fn
            {:__aliases__, meta, parts} = node, acc ->
              if Enum.all?(parts, &is_atom/1),
                do: {node, [{meta[:line], Enum.map(parts, &Atom.to_string/1)} | acc]},
                else: {node, acc}

            node, acc ->
              {node, acc}
          end)

        Enum.sort(found)

      {:error, _unparsable} ->
        []
    end
  end
end
