defmodule Ops.LandTest do
  @moduledoc """
  `coding-loop/FR-249`: one command merges branches onto `origin/main` in a
  prepared `land/` worktree, runs the gates there and prints the push
  without pushing; the first failing step stops it with its fix.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  # protects: coding-loop/FR-249

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    stub = Path.join(dir, "bin/mix")
    File.mkdir_p!(Path.dirname(stub))

    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s %s %s\\n' "$(basename "$PWD")" "$GATEHOUSE_ACTOR" "$*" >> "#{dir}/mix.log"
    if [ "$1" = "${STUB_FAIL:-}" ]; then echo "$1 is red"; exit 1; fi
    if [ "$1" = openspec.check ] && [ -n "${STUB_MOVE:-}" ]; then
      git --git-dir="#{dir}/origin.git" update-ref refs/heads/main refs/heads/side
    fi
    exit 0
    """)

    File.chmod!(stub, 0o755)

    origin = Path.join(dir, "origin.git")
    main = Path.join(dir, "repo")
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git(dir, ["clone", "-q", origin, main])
    put(main, ".gatehouse.exs", "[]\n")
    put(main, "mix.exs", "")
    put(main, "mix.lock", "%{}\n")
    put(main, ".gitignore", "deps/\n_build/\n")
    commit(main, "init")
    git(main, ["push", "-q", "origin", "main"])

    for name <- ["one", "two"] do
      git(main, ["switch", "-q", "-c", "lane/" <> name, "main"])
      put(main, name <> ".txt", name)
      commit(main, name)
    end

    git(main, ["switch", "-q", "-c", "side", "main"])
    put(main, "side.txt", "side")
    commit(main, "side")
    git(main, ["push", "-q", "origin", "side"])
    git(main, ["switch", "-q", "main"])

    env = [{"PATH", Path.dirname(stub) <> ":" <> System.get_env("PATH")} | identity()]

    {:ok,
     main: main,
     origin: origin,
     log: Path.join(dir, "mix.log"),
     wt: Path.join(dir, "repo-wt/land-one"),
     opts: [mix: stub, env: env]}
  end

  @tag scenario: "coding-loop/FR-249/S1"
  test "branches merge in a land tree, the gates pass and nothing is pushed", ctx do
    before = rev(ctx.origin, "main")

    assert {{:ok, push}, _} = land(ctx, ["lane/one", "lane/two"])

    assert push =~ "git -C #{ctx.wt} push origin HEAD:main"
    assert String.trim(git(ctx.wt, ["branch", "--show-current"])) == "land/one"
    assert File.read!(Path.join(ctx.wt, "one.txt")) == "one"
    assert File.read!(Path.join(ctx.wt, "two.txt")) == "two"

    assert File.read!(ctx.log) =~
             "land-one orchestrator precommit\nland-one orchestrator openspec.check\n"

    assert rev(ctx.origin, "main") == before
  end

  @tag scenario: "coding-loop/FR-249/S2"
  test "a red gate stops the landing with its fix and a second run continues", ctx do
    red = Keyword.update!(ctx.opts, :env, &[{"STUB_FAIL", "precommit"} | &1])

    assert {{:error, message}, _} = land(%{ctx | opts: red}, ["lane/one", "lane/two"])
    assert message =~ "`mix precommit` failed in #{ctx.wt}"
    assert message =~ "fix:"
    refute File.read!(ctx.log) =~ "openspec.check"

    assert {{:ok, _push}, _} = land(ctx, ["lane/one", "lane/two"])
    assert File.read!(ctx.log) =~ "openspec.check"
  end

  @tag scenario: "coding-loop/FR-249/S3"
  test "origin/main moving during the gates stops the landing before a push", ctx do
    moved = Keyword.update!(ctx.opts, :env, &[{"STUB_MOVE", "1"} | &1])

    assert {{:error, message}, _} = land(%{ctx | opts: moved}, ["lane/one", "lane/two"])
    assert message =~ "origin/main moved"
    assert message =~ "git -C #{ctx.wt} merge --no-edit origin/main"
  end

  @tag scenario: "coding-loop/FR-249/S4"
  test "an unknown branch creates nothing; a conflict names the fix", ctx do
    assert {{:error, message}, _} = land(ctx, ["lane/one", "lane/none"])
    assert message =~ "no such branch: lane/none"
    refute File.exists?(Path.join(Path.dirname(ctx.wt), "land-one"))

    git(ctx.main, ["switch", "-q", "-c", "lane/clash", "main"])
    put(ctx.main, "one.txt", "clash")
    commit(ctx.main, "clash")
    git(ctx.main, ["switch", "-q", "main"])

    assert {{:error, message}, _} = land(ctx, ["lane/one", "lane/clash"], name: "clash")
    assert message =~ "merging lane/clash failed"
    assert message =~ "commit --no-edit"
    refute File.exists?(ctx.log) and File.read!(ctx.log) =~ "land-clash orchestrator precommit"
  end

  defp land(ctx, branches, opts \\ []) do
    with_io(fn -> Ops.Land.run(ctx.main, branches, opts ++ ctx.opts) end)
  end

  defp identity do
    for {name, value} <- [
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@example.com"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@example.com"},
          {"GIT_CONFIG_GLOBAL", "/dev/null"}
        ],
        do: {name, value}
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit(root, message) do
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", message])
  end

  defp rev(git_dir, ref), do: git(git_dir, ["rev-parse", ref])

  defp git(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], env: identity(), stderr_to_stdout: true)
    out
  end
end
