defmodule Gatehouse.SourceRules.TestCodeInLib do
  @moduledoc """
  A `lib` file that wraps a `defmodule` in `Mix.env() == :test` is test code a
  release ships and a snapshot lists (`testing/FR-928`); it belongs under the
  package's `test_kit/`. The files are the `lib:` glob of `source_rules:` in
  `.gatehouse.exs`. A branch inside a module body is not a finding.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @name "test_code_in_lib"

  @impl true
  def rules do
    [
      rule(@name, fn root ->
        globs = Keyword.get(Gatehouse.Config.section(:source_rules, root), :lib, [])

        forbids(
          @name,
          globs,
          ast(&test_only_module?/1),
          "a module compiled only in test lives under `test_kit/`, not `lib`"
        ).check.(root)
      end)
    ]
  end

  defp test_only_module?({:if, _, [condition, blocks]}),
    do: env_test?(condition) and defines_module?(blocks)

  defp test_only_module?(_node), do: false

  defp env_test?(condition) do
    any?(condition, fn
      {:==, _, [left, right]} -> :test in [left, right] and Enum.any?([left, right], &mix_env?/1)
      _ -> false
    end)
  end

  defp mix_env?({{:., _, [{:__aliases__, _, [:Mix]}, :env]}, _, []}), do: true
  defp mix_env?(_), do: false

  defp defines_module?(blocks), do: any?(blocks, &match?({:defmodule, _, _}, &1))

  defp any?(ast, pred) do
    {_, found?} =
      Macro.prewalk(ast, false, fn node, acc -> {node, acc or pred.(node)} end)

    found?
  end
end
