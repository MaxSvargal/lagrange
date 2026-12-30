# protects: coding-loop/FR-10319 a git call that hangs is killed at its bound and names the bound, and coding-loop/FR-12439 a runner commit killed at its bound is made once more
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

  # A git whose first `n` commits hang; it logs each call's verb and drops an index lock.
  defp hanging!(dir, n) do
    git = Path.join(dir, "git")
    real = Gatehouse.Executable.command("git")

    File.write!(git, """
    #!/bin/sh
    case " $* " in
      *" commit "*)
        echo x >> "#{dir}/tries"
        if [ "$(wc -l < "#{dir}/tries")" -le #{n} ]; then
          : > "$2/.git/index.lock"
          echo "Compiling 900 files (.ex)" > "$2/.git/gatehouse-commit.log.step"
          exec sleep 25
        fi ;;
    esac
    exec "#{real}" "$@"
    """)

    File.chmod!(git, 0o755)
    repo = Path.join(dir, "repo")
    {_, 0} = System.cmd(real, ["init", "-q", repo])
    {_, 0} = System.cmd(real, ["-C", repo, "config", "user.email", "t@example.com"])
    {_, 0} = System.cmd(real, ["-C", repo, "config", "user.name", "t"])
    Gatehouse.Config.put_scoped(:git, git)
    repo
  end

  defp tries(dir), do: dir |> Path.join("tries") |> File.read!() |> String.split() |> length()

  @commit ["commit", "-q", "--allow-empty", "-m", "m"]

  @tag scenario: "coding-loop/FR-12439/S1"
  @tag timeout: 60_000
  test "a runner commit killed at its bound is made once more", %{tmp_dir: dir} do
    repo = hanging!(dir, 1)

    assert {:ok, _} = Git.run(repo, @commit, env: Git.runner_env(), timeout: 2)
    assert tries(dir) == 2
    assert {:ok, "m"} = Git.run(repo, ["log", "--format=%s"])
  end

  @tag scenario: "coding-loop/FR-12439/S2"
  @tag timeout: 60_000
  test "a runner commit killed twice fails with what its hook printed", %{tmp_dir: dir} do
    repo = hanging!(dir, 9)

    assert {:error, {124, out}} = Git.run(repo, @commit, env: Git.runner_env(), timeout: 2)
    assert out =~ "timed out after 2 s"
    assert out =~ "Compiling 900 files"
    assert tries(dir) == 2
    refute File.exists?(Path.join(repo, ".git/index.lock"))
  end

  @tag scenario: "coding-loop/FR-12439/S3"
  @tag timeout: 60_000
  test "a commit in a person's checkout is not repeated and its lock stays", %{tmp_dir: dir} do
    repo = hanging!(dir, 9)

    assert {:error, {124, _}} = Git.run(repo, @commit, timeout: 2)
    assert tries(dir) == 1
    assert File.exists?(Path.join(repo, ".git/index.lock"))
  end
end
