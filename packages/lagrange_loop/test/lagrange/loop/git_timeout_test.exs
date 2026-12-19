# protects: coding-loop/FR-10319 a git call that hangs is killed at its bound and names the bound
defmodule Lagrange.Loop.GitTimeoutTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Git

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "coding-loop/FR-10319/S1"
  @tag timeout: 30_000
  test "a hanging git fetch is killed at its bound", %{tmp_dir: dir} do
    git = Path.join(dir, "git")
    File.write!(git, "#!/bin/sh\nexec sleep 25\n")
    File.chmod!(git, 0o755)
    Gatehouse.Config.put_scoped(:git, git)

    {micros, result} = :timer.tc(fn -> Git.run(dir, ["fetch", "-q", "origin"], timeout: 1) end)

    assert {:error, {124, out}} = result
    assert out =~ "git fetch -q origin timed out after 1 s"
    assert micros < 15_000_000
  end
end
