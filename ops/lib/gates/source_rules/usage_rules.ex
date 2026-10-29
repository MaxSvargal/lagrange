defmodule Ops.Gates.SourceRules.UsageRules do
  @moduledoc "Every framework package ships its usage rules, and every Spark DSL its `spark.cheat_sheets` alias (`testing/FR-294`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [rule: 2, files: 2, lines: 4, code: 1, text: 1]

  @impl true
  def rules,
    do: [rule("package_usage_rules", &usage_rules/1), rule("dsl_cheat_sheets", &cheat_sheets/1)]

  defp usage_rules(root) do
    for lib <- files(root, "packages/*/lib"),
        package = Path.dirname(lib),
        not File.regular?(Path.join([root, package, "usage-rules.md"])),
        do: %{
          file: package,
          line: nil,
          message:
            "has a lib/ and no usage-rules.md; write what the package is for, its entry points and what not to call (`testing/FR-294`)"
        }
  end

  defp cheat_sheets(root) do
    for file <- files(root, "packages/*/lib/**/*.ex"),
        [line | _] <- [lines(root, file, :spark_extension, code(text("use Spark.Dsl.Extension")))],
        package = file |> Path.split() |> Enum.take(2) |> Path.join(),
        not cheat_sheets?(root, package),
        extension <- extensions(Path.join(root, file)),
        do: %{
          file: file,
          line: line,
          message:
            "#{package} defines the Spark extension #{extension} and its mix.exs has no `spark.cheat_sheets` alias (`testing/FR-294`)"
        }
  end

  defp cheat_sheets?(root, package) do
    case File.read(Path.join([root, package, "mix.exs"])) do
      {:ok, mix} -> String.contains?(mix, "spark.cheat_sheets")
      {:error, _} -> false
    end
  end

  defp extensions(path) do
    case Code.string_to_quoted(File.read!(path)) do
      {:ok, ast} -> walk(ast, [])
      {:error, _} -> []
    end
  end

  defp walk({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, outer) do
    name = outer ++ parts
    here = if Enum.any?(statements(body), &spark_use?/1), do: [Enum.join(name, ".")], else: []
    here ++ walk(body, name)
  end

  defp walk({_, _, args}, outer) when is_list(args), do: Enum.flat_map(args, &walk(&1, outer))
  defp walk(list, outer) when is_list(list), do: Enum.flat_map(list, &walk(&1, outer))
  defp walk({left, right}, outer), do: walk(left, outer) ++ walk(right, outer)
  defp walk(_node, _outer), do: []

  defp statements({:__block__, _, body}), do: body
  defp statements(body), do: [body]

  defp spark_use?({:use, _, [{:__aliases__, _, [:Spark, :Dsl, :Extension]} | _]}), do: true
  defp spark_use?(_node), do: false
end
