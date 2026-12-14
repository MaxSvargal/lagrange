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

  # The 2026-12-10 incident: a bare init run under a caller's GIT_DIR set the caller's core.bare.
  @tag scenario: "testing/FR-9160/S1"
  test "a test VM started under a caller's repository variables leaves that repository alone",
       %{tmp_dir: dir} do
    caller = Path.join(dir, "caller")
    {_, 0} = System.cmd("git", ["init", "-q", "-b", "main", caller])
    target = Path.join(dir, "origin.git")

    git_dir = Path.join(caller, ".git")

    inherited = [
      {"GIT_DIR", git_dir},
      {"GIT_WORK_TREE", caller},
      {"GIT_INDEX_FILE", Path.join(git_dir, "index")},
      {"GIT_COMMON_DIR", git_dir},
      {"GIT_OBJECT_DIRECTORY", Path.join(git_dir, "objects")},
      {"GIT_ALTERNATE_OBJECT_DIRECTORIES", Path.join(git_dir, "objects")},
      {"GIT_PREFIX", "lib/"}
    ]

    assert Enum.map(inherited, &elem(&1, 0)) == Gatehouse.Tests.GitEnv.location()

    run = fn isolate?, env ->
      File.rm_rf!(target)
      File.mkdir_p!(target)

      code = """
      if #{isolate?}, do: Gatehouse.Tests.GitEnv.isolate()
      for name <- #{inspect(Gatehouse.Tests.GitEnv.location())}, System.get_env(name), do: IO.puts(name)
      System.cmd("git", ["init", "-q", "--bare", "-b", "main"], cd: #{inspect(target)})
      """

      {out, 0} =
        System.cmd("elixir", code_path() ++ ["-e", code],
          env: Gatehouse.Tests.ChildEnv.env(env),
          stderr_to_stdout: true
        )

      {bare, _} =
        System.cmd("git", ["config", "--file", Path.join(caller, ".git/config"), "core.bare"])

      {String.split(out, "\n", trim: true), String.trim(bare)}
    end

    # The oracle: without the isolation the same init flips the caller's repository; GIT_DIR alone
    # is enough (git refuses a bare init beside GIT_WORK_TREE, so the oracle leaves the rest out).
    assert {_, "true"} = run.(false, [{"GIT_DIR", git_dir}])

    {_, 0} =
      System.cmd("git", [
        "config",
        "--file",
        Path.join(caller, ".git/config"),
        "core.bare",
        "false"
      ])

    assert run.(true, inherited) == {[], "false"}
    assert File.exists?(Path.join(target, "HEAD"))
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
end
