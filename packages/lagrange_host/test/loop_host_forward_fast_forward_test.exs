# protects: deployment/FR-1935 the mirror's forward moves public main and green by fast-forward only, and records a refusal instead of overwriting
defmodule LagrangeHost.LoopHostForwardFastForwardTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase

  defp converge(dir, rows) do
    vars = %{
      "lagrange_loop_group" => group(),
      "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
      "lagrange_loop_mirror_owner" => user(),
      "lagrange_loop_key_owner" => user(),
      "lagrange_loop_mirror_root_group" => group(),
      "lagrange_loop_repos" => rows,
      "lagrange_loop_check_hosts" => []
    }

    assert {out, 0} = play(dir, vars, ~w(mirrors.yml), [])
    out
  end

  defp key!(dir) do
    key = Path.join(dir, "keys/lagrange_forward")
    File.mkdir_p!(Path.dirname(key))
    File.write!(key, "not a key\n")
    key
  end

  defp row(dir, name),
    do: %{
      "name" => name,
      "branch" => "main",
      "forward" => Path.join(dir, "public/#{name}.git"),
      "forward_key" => key!(dir)
    }

  defp commit!(work, file) do
    File.write!(Path.join(work, file), file <> "\n")
    git(["add", file], cd: work)
    git(["commit", "-q", "-m", file], cd: work)
    git(~w(rev-parse HEAD), cd: work)
  end

  # A public repository at A, a work clone at B (a child of A), and the converged mirror.
  defp setup_forward(dir) do
    public = Path.join(dir, "public/lagrange.git")
    git(~w(init -q --bare --initial-branch=main #{public}))
    work = Path.join(dir, "work")
    git(~w(init -q --initial-branch=main #{work}))
    a = commit!(work, "a")
    git(~w(push -q #{public} main), cd: work)
    b = commit!(work, "b")
    converge(dir, [row(dir, "lagrange")])
    %{public: public, work: work, mirror: Path.join(dir, "srv/git/lagrange.git"), a: a, b: b}
  end

  defp push_mirror!(work, mirror) do
    {out, 0} =
      System.cmd("git", ["push", "-q", mirror, "main", "main:green"],
        cd: work,
        stderr_to_stdout: true,
        env: [{"LAGRANGE_FORWARD_WAIT", "1"}, {"GIT_CONFIG_GLOBAL", "/dev/null"}]
      )

    out
  end

  defp head(repo, ref), do: git(["rev-parse", ref], cd: repo)

  @tag scenario: "deployment/FR-1935/S1"
  test "a mirror main ahead of the public main fast-forwards it", %{tmp_dir: dir} do
    %{public: public, work: work, mirror: mirror, b: b} = setup_forward(dir)

    push_mirror!(work, mirror)

    assert head(public, "main") == b
    state = File.read!(Path.join(mirror, "forward.state"))
    assert state =~ ~r/^refs\/heads\/main\t#{b}\tok\t/m, state
  end

  @tag scenario: "deployment/FR-1935/S2"
  test "a public main that moved is never overwritten", %{tmp_dir: dir} do
    %{public: public, work: work, mirror: mirror, a: a, b: b} = setup_forward(dir)

    other = Path.join(dir, "other")
    git(~w(clone -q #{public} #{other}))
    c = commit!(other, "c")
    git(~w(push -q origin main), cd: other)
    refute c in [a, b]

    push_mirror!(work, mirror)

    {out, status} =
      System.cmd(
        "sh",
        ["-c", ~S(printf '%s\n' "$1" | sh hooks/post-receive), "sh", "#{a} #{b} refs/heads/main"],
        cd: mirror,
        stderr_to_stdout: true,
        env: [{"LAGRANGE_FORWARD_WAIT", "1"}, {"GIT_DIR", "."}]
      )

    assert status == 0, out
    assert head(public, "main") == c
    state = File.read!(Path.join(mirror, "forward.state"))
    assert state =~ ~r/^refs\/heads\/main\t#{c}\trefused: public moved\t/m, state
    assert File.read!(Path.join(mirror, "forward-diverged")) == "#{c}\t#{b}\n"
  end

  @tag scenario: "deployment/FR-1935/S3"
  test "no forced refspec names main or green", %{tmp_dir: dir} do
    converge(dir, [row(dir, "lagrange"), row(dir, "resher")])

    for name <- ~w(lagrange resher) do
      hook = File.read!(Path.join(dir, "srv/git/#{name}.git/hooks/post-receive"))
      assert hook =~ "forward ", name

      for word <- ["--force", "--force-with-lease", "+refs/heads/main", "+refs/heads/green"],
          do: refute(hook =~ word, "#{name} holds #{word}")

      assert hook =~ "'+refs/heads/*:refs/heads/*' '^refs/heads/main' '^refs/heads/green'", name
    end
  end
end
