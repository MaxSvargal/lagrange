defmodule Ops.Gates.SourceRules.TempNames do
  @moduledoc """
  A name under the shared temporary directory never takes its unique part
  from `System.unique_integer`: the count starts again in each VM, so two
  processes, or two accounts, take the same name.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [rule: 2, files: 2]

  @rule "temp_names"
  @globs ["packages/*/lib/**/*.ex", "packages/*/priv/mix/**/*.exs", "ops/lib/**/*.ex"]

  @impl true
  def rules, do: [rule(@rule, &check/1)]

  defp check(root) do
    bare = Gatehouse.SourceRules.ast(&bare?/1)

    for rel <- files(root, @globs),
        source = File.read!(Path.join(root, rel)),
        source =~ "tmp_dir",
        line <- bare.(source) do
      %{
        file: rel,
        line: line,
        message:
          "names a temporary file by `System.unique_integer`, which another process repeats; " <>
            "use `Gatehouse.TempPath.with_path/3` or `path/2`, or, in a package without " <>
            "gatehouse, `System.pid()` and `:rand.uniform/1`"
      }
    end
  end

  defp bare?({{:., _, [{:__aliases__, _, [:Path]}, :join]}, _, args}),
    do: calls?(args, [:tmp_dir!, :tmp_dir]) and calls?(args, [:unique_integer])

  defp bare?(_node), do: false

  defp calls?(ast, names) do
    {_, found?} =
      Macro.prewalk(ast, false, fn
        {{:., _, [{:__aliases__, _, [:System]}, name]}, _, _} = node, found? ->
          {node, found? or name in names}

        node, found? ->
          {node, found?}
      end)

    found?
  end
end
