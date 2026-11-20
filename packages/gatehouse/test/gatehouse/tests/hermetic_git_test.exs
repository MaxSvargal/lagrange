defmodule Gatehouse.Tests.HermeticGitTest do
  use ExUnit.Case, async: true
  # guards: Gatehouse.Tests.Recorder.attach/0 keeps the host's git config out of the test VM

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "testing/FR-1443/S1"
  test "a test's repository sees only its own config and commits with no identity of its own",
       %{tmp_dir: dir} do
    git = fn args -> System.cmd("git", args, cd: dir, stderr_to_stdout: true) end

    {_, 0} = git.(["init", "-q"])
    {listing, 0} = git.(["config", "--list", "--show-origin"])

    origins =
      for line <- String.split(listing, "\n", trim: true),
          [origin | _] = String.split(line, "\t"),
          uniq: true,
          do: origin

    assert origins == [
             "file:" <> Application.app_dir(:gatehouse, "priv/test_gitconfig"),
             "file:.git/config"
           ]

    assert {"refs/heads/main\n", 0} = git.(["symbolic-ref", "HEAD"])

    File.write!(Path.join(dir, "a"), "a")
    {_, 0} = git.(["add", "a"])
    assert {_, 0} = git.(["commit", "-q", "-m", "a"])
  end
end
