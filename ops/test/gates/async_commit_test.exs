defmodule Ops.Gates.AsyncCommitTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir) do
    SourceRules.load()
    SourceRules.findings(dir, "async_commit")
  end

  defp module(name, use_line, body) do
    "defmodule #{name} do\n  #{use_line}\n#{body}\nend\n"
  end

  @commits [
    {"@moduletag :committing", "  @moduletag :committing"},
    {"@tag :committing", "  @tag :committing\n  test \"t\" do\n  end"},
    {"committing_tenant", "  test \"t\" do\n    Database.committing_tenant(Repo)\n  end"},
    {"Sandbox.mode auto", "  setup do\n    Ecto.Adapters.SQL.Sandbox.mode(Repo, :auto)\n  end"},
    {"Sandbox.checkout unsandboxed",
     "  test \"t\" do\n    Ecto.Adapters.SQL.Sandbox.checkout(Repo, sandbox: false)\n  end"},
    {"unboxed_run",
     "  test \"t\" do\n    Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, & &1)\n  end"}
  ]

  for {name, body} <- @commits do
    @tag subject: "testing/FR-926/S1"
    @body body
    test "an async module committing through #{name} fails and is named", %{tmp_dir: dir} do
      put(
        dir,
        "packages/p/test/a_test.exs",
        module("P.ATest", "use DataCase, async: true", @body)
      )

      assert [%{file: "packages/p/test/a_test.exs", line: 1, message: message}] = findings(dir)
      assert message =~ "P.ATest"
    end
  end

  test "a serial module may commit, and an async one that does not commit passes", %{tmp_dir: dir} do
    put(
      dir,
      "packages/p/test/a_test.exs",
      module("P.ATest", "use DataCase, async: false", "  @moduletag :committing")
    )

    put(
      dir,
      "packages/p/test/b_test.exs",
      module("P.BTest", "use DataCase, async: true", "  # @moduletag :committing")
    )

    assert findings(dir) == []
  end

  test "each module of a file answers for itself", %{tmp_dir: dir} do
    put(
      dir,
      "packages/p/test/a_test.exs",
      module("P.ATest", "use DataCase, async: true", "") <>
        module("P.BTest", "use DataCase, async: false", "  @moduletag :committing")
    )

    assert findings(dir) == []
  end
end
