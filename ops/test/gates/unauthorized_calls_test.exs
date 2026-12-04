defmodule Ops.Gates.UnauthorizedCallsTest do
  @moduledoc "`platform/FR-341`: a package's unauthorized calls only fall."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    git(dir, ["init", "-b", "main", "-q"])
    git(dir, ["config", "user.email", "t@example.com"])
    git(dir, ["config", "user.name", "t"])
    :ok
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir) do
    SourceRules.load()
    SourceRules.findings(dir, "unauthorized_calls")
  end

  defp module(body), do: "defmodule Pkg do\n  def run(x) do\n    #{body}\n  end\nend\n"

  @tag scenario: "platform/FR-341/S1"
  test "a new unauthorized call fails with its line", %{tmp_dir: dir} do
    put(dir, "packages/pkg/lib/pkg.ex", module("Ash.read!(x, authorize?: false)"))
    put(dir, "ops/baselines/unauthorized_calls.ceiling", "pkg 0\n")

    assert [%{file: "packages/pkg/lib/pkg.ex", line: 3, message: message}] = findings(dir)
    assert message =~ "pkg has 1 unauthorized calls over its row of 0"

    put(dir, "ops/baselines/unauthorized_calls.ceiling", "pkg 1\n")
    assert [] = findings(dir)
  end

  @tag scenario: "platform/FR-341/S1"
  test "a package without a row is held at zero, and every shape counts", %{tmp_dir: dir} do
    put(dir, "packages/pkg/lib/pkg.ex", module("Keyword.put(x, :authorize?, false)"))
    assert [%{line: 3}] = findings(dir)

    put(dir, "packages/pkg/lib/pkg.ex", module("authorize?(false)"))
    assert [%{line: 3}] = findings(dir)
  end

  test "a row above the count is lowered", %{tmp_dir: dir} do
    put(dir, "packages/pkg/lib/pkg.ex", module("x"))
    put(dir, "ops/baselines/unauthorized_calls.ceiling", "pkg 1\n")

    assert [%{file: "ops/baselines/unauthorized_calls.ceiling", message: message}] = findings(dir)
    assert message =~ "lower it to 0"
  end

  @tag scenario: "platform/FR-341/S2"
  test "text that says the words does not count", %{tmp_dir: dir} do
    put(dir, "packages/pkg/lib/pkg.ex", """
    defmodule Pkg do
      @moduledoc "reads with `authorize?: false`"
      # authorize?: false
      def run, do: "authorize?: false"
    end
    """)

    assert [] = findings(dir)
  end
end
