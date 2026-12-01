defmodule Ops.Gates.ChildRunEnvTest do
  # protects: testing/FR-026 - the source rule child_run_env refuses a
  # test-side System.cmd of mix or elixir whose env: is not
  # Gatehouse.Tests.ChildEnv.env/1, and names a seam row with nothing left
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
    SourceRules.findings(dir, "child_run_env")
  end

  defp test_file(call), do: "defmodule P.ATest do\n  defp run do\n    #{call}\n  end\nend\n"

  @refused [
    {"mix with no options", ~s|System.cmd("mix", ["test"])|},
    {"mix with a hand env", ~s|System.cmd("mix", ["test"], env: [{"MIX_ENV", "test"}])|},
    {"elixir with a hand env bound before",
     ~s|System.cmd("elixir", ["-e", "1"], cd: "x", env: env, stderr_to_stdout: true)|},
    {"a found elixir", ~s|System.cmd(System.find_executable("elixir"), [], env: [])|}
  ]

  @passed [
    {"the helper with the caller's pairs",
     ~s|System.cmd("mix", ["test"], cd: "x", env: Gatehouse.Tests.ChildEnv.env([{"MIX_ENV", "test"}]))|},
    {"the helper through an alias", ~s|System.cmd("elixir", [], env: ChildEnv.env())|},
    {"another command", ~s|System.cmd("git", ["status"])|}
  ]

  @tag subject: "testing/FR-026/a-test-child-run-without-the-helper-env-is-refused"
  test "a child mix or elixir run without the helper's env is named; with it, or another command, passes",
       %{tmp_dir: dir} do
    for {name, call} <- @refused do
      put(dir, "packages/p/test/a_test.exs", test_file(call))

      assert [%{file: "packages/p/test/a_test.exs", line: 3, message: message}] = findings(dir),
             name

      assert message =~ "ChildEnv.env"
    end

    for {name, call} <- @passed do
      put(dir, "ops/test/a_test.exs", test_file(call))
      File.rm_rf!(Path.join(dir, "packages"))
      assert findings(dir) == [], name
    end
  end

  @tag subject: "testing/FR-026/a-child-run-outside-test-is-not-the-rules"
  test "a child run under lib/ is not a test's and passes", %{tmp_dir: dir} do
    put(dir, "packages/p/lib/a.ex", test_file(~s|System.cmd("mix", ["test"])|))

    assert findings(dir) == []
  end
end
