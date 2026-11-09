defmodule Ops.PackageTmpUntrackedGateTest do
  @moduledoc """
  `@tag :tmp_dir` and the generator tests write under `packages/<name>/tmp`:
  whole scaffolded apps, each with a vendored copy of the runner and the
  kit. They are output, ignored by git. A tracked copy would be stale the
  day the source changes, and the source scans (`group_kill_test.exs`) would
  read a runner that no longer exists.
  """
  # guards: packages/*/tmp, generated test output stays ignored and out of git
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)

  defp git(args), do: System.cmd("git", args, cd: @root, stderr_to_stdout: true)

  test "no file under a package's tmp directory is tracked" do
    {out, 0} = git(["ls-files", "--", "packages/*/tmp/*"])

    assert out == "",
           "generated test output is tracked; `git rm -r --cached` it:\n#{out}"
  end

  test "every package's tmp directory is ignored" do
    packages =
      for dir <- Path.wildcard(Path.join(@root, "packages/*")),
          File.dir?(dir),
          do: Path.basename(dir)

    assert packages != []

    unignored =
      for name <- packages,
          {_out, status} = git(["check-ignore", "-q", "packages/#{name}/tmp/probe/file.ex"]),
          status != 0,
          do: name

    assert unignored == [],
           "add /packages/*/tmp/ to .gitignore; these packages' tmp is not ignored: #{inspect(unignored)}"
  end
end
