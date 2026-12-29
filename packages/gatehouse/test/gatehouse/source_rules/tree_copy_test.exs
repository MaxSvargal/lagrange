defmodule Gatehouse.SourceRules.TreeCopyTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script "packages/gatehouse/priv/bin/gatehouse-clone-tree"

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir, name),
    do: SourceRules.findings([Gatehouse.SourceRules.Shell], dir, name, [])

  @tag subject: ["Gatehouse.SourceRules.Shell/elixir-tree-copy", "testing/FR-2058/S1"]
  test "an Elixir copy of `_build` is refused and names the clone", %{tmp_dir: dir} do
    put(dir, "lib/a.ex", """
    defmodule A do
      def run(root, to), do: System.cmd("cp", ["-p", "-R", Path.join(root, "_build"), to])
    end
    """)

    put(dir, "lib/b.ex", ~S|File.cp_r!("#{root}/deps", to)|)

    put(dir, "lib/c.ex", ~S{root |> Path.join("_build") |> File.cp_r!(to)})
    put(dir, "test/d_test.exs", ~S|File.cp_r(from, Path.join(to, "deps"))|)

    assert [
             %{file: "lib/a.ex", line: 2, message: message},
             %{file: "lib/b.ex", line: 1},
             %{file: "lib/c.ex", line: 1},
             %{file: "test/d_test.exs", line: 1}
           ] = findings(dir, "elixir_tree_copy")

    assert message =~ "Gatehouse.Tree.clone/2"
    assert message =~ @script
  end

  @tag subject: ["Gatehouse.SourceRules.Shell/shell-tree-copy", "testing/FR-2058/S2"]
  test "a shell copy of `deps` is refused and the clone script is not", %{tmp_dir: dir} do
    copy = ~s(cp -R "$dir/deps" "$shadow/deps"\n)
    put(dir, "ops/a.sh", "set -eu\n" <> copy)
    put(dir, "ops/b.sh", ~s(cp -r _build "$to"\n))

    put(
      dir,
      "ops/ok.sh",
      "# " <> copy <> ~s(cp -a deps/x "$to"\ncp -R src "$to" && mix deps.get\n)
    )

    put(dir, @script, copy)

    assert [%{file: "ops/a.sh", line: 2}, %{file: "ops/b.sh", line: 1}] =
             findings(dir, "shell_tree_copy")
  end

  @tag subject: "testing/FR-2058/S3"
  test "another recursive copy passes", %{tmp_dir: dir} do
    put(dir, "lib/a.ex", """
    defmodule A do
      def run(fixtures, tmp), do: File.cp_r(fixtures, tmp)
      def cmd(from, to), do: System.cmd("cp", ["-R", from, to])
      def one(to), do: System.cmd("cp", ["-p", "deps/a", to])
    end
    """)

    assert findings(dir, "elixir_tree_copy") == []
  end
end
