defmodule Lagrange.Loop.AsyncModulesTest do
  @moduledoc """
  `testing/FR-1625` -- the loop's test modules run side by side unless they
  touch what the whole node shares. The `:source_rules` step checks the tree
  with the `async_modules_alone` and `async_modules_shared` rows of
  `ops/declared_rules.exs` on every gate; this test proves those rows over
  fixture files.
  """
  # protects: testing/FR-1625
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.Declared

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @rows Path.expand("../../../ops/declared_rules.exs", __DIR__)
  @rel "packages/lagrange_loop/test/x_test.exs"

  # Built, not written out: the rows read this file too.
  defp module(flag, body),
    do: "defmodule XTest do\n" <> "  use ExUnit.Case, async: " <> flag <> "\n#{body}\nend\n"

  defp found(dir, name, source) do
    path = Path.join(dir, @rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, source)
    for f <- Declared.findings(dir, @rows, name), do: {f.file, f.line}
  end

  @tag scenario: "testing/FR-1625/S1"
  test "a module that touches no node-wide state runs async", %{tmp_dir: dir} do
    assert found(dir, :async_modules_alone, module("false", "  test \"a\", do: :ok")) ==
             [{@rel, 2}]

    assert found(dir, :async_modules_alone, module("true", "  test \"a\", do: :ok")) == []
  end

  test "a module that changes the working directory, the node's config or stderr runs alone",
       %{tmp_dir: dir} do
    for call <- [
          "File." <> "cd!(dir)",
          "Gatehouse.Config." <> "put_override(:a, 1)",
          ":code." <> "add_path(dir)",
          ":logger." <> "remove_handler(:default)",
          "System." <> "put_env(\"A\", \"1\")",
          "System.fetch_env!(\"GIT_TRACE2" <> "_EVENT\")"
        ] do
      assert found(dir, :async_modules_shared, module("true", "  test \"a\", do: #{call}")) ==
               [{@rel, 2}]

      assert found(dir, :async_modules_alone, module("false", "  test \"a\", do: #{call}")) == []
    end
  end
end
