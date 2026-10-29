defmodule Lagrange.Product.Wiring do
  @moduledoc """
  Each place a product knows the framework checkout beyond resolving its
  dependencies (`platform/FR-079`): a `lagrange.exs`, an evaluation of one,
  a config import from outside the product's `config/`, and a test helper
  naming a package's migrations directory.
  """

  @sources ~w(mix.exs .gatehouse.exs config/**/*.exs test/**/*.exs apps/*/mix.exs
              apps/*/config/**/*.exs apps/*/test/**/*.exs)
  @evaluation ~r/"[^"\n]*lagrange\.exs"[^\n]*Code\.eval_file|Code\.eval_file\(\s*"[^"\n]*lagrange\.exs"/
  @migrations ~r/lagrange_\w+\/(?:priv\/repo|dev\/standalone)|packages\[:lagrange_\w+\]|dev\/standalone\/migrations/

  @type finding :: {path :: String.t(), line :: pos_integer(), message :: String.t()}

  @doc "The findings in the product at `root`, by path and line."
  @spec findings(Path.t()) :: [finding()]
  def findings(root) do
    files =
      for glob <- @sources,
          path <- Path.wildcard(Path.join(root, glob), match_dot: true),
          not String.contains?(path, ["/deps/", "/_build/"]),
          do: {Path.relative_to(path, root), File.read!(path)}

    checkout(root) ++ Enum.flat_map(Enum.sort(files), &file_findings/1)
  end

  defp checkout(root) do
    if File.exists?(Path.join(root, "lagrange.exs")),
      do: [{"lagrange.exs", 1, "names the checkout; resolve it in mix.exs's lagrange/1"}],
      else: []
  end

  defp file_findings({path, source}) do
    evaluations(path, source) ++ imports(path, source) ++ migrations(path, source)
  end

  defp evaluations(path, source) do
    for {line, number} <- numbered(source),
        Regex.match?(@evaluation, line),
        do: {path, number, "evaluates lagrange.exs"}
  end

  defp migrations(path, source) do
    if Path.basename(path) == "test_helper.exs",
      do:
        for(
          {line, number} <- numbered(source),
          Regex.match?(@migrations, line),
          do:
            {path, number, "names a package's migrations; use LagrangeTestKit.migration_paths/0"}
        ),
      else: []
  end

  defp imports(path, source) do
    with true <- String.contains?(path, "config/"),
         {:ok, ast} <- Code.string_to_quoted(source) do
      {_ast, found} =
        Macro.prewalk(ast, [], fn
          {:import_config, meta, [file]} = node, acc ->
            if inside_config?(file),
              do: {node, acc},
              else: {node, [{path, meta[:line], "imports config from outside config/"} | acc]}

          node, acc ->
            {node, acc}
        end)

      Enum.reverse(found)
    else
      _no_config -> []
    end
  end

  defp inside_config?(file) when is_binary(file),
    do: String.starts_with?(Path.expand(file, "/config"), "/config/")

  defp inside_config?({:<<>>, _meta, parts}),
    do: Enum.all?(parts, &(is_binary(&1) or match?({:"::", _, _}, &1))) and not dot_dot?(parts)

  defp inside_config?(_variable), do: false

  defp dot_dot?(parts), do: Enum.any?(parts, &(is_binary(&1) and String.contains?(&1, "..")))

  defp numbered(source), do: source |> String.split("\n") |> Enum.with_index(1)
end
