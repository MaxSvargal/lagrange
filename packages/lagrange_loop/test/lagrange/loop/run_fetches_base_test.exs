defmodule Lagrange.Loop.RunFetchesBaseTest do
  # protects: coding-loop/FR-1504 a loop run starts from its fetched base.
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Git

  defp stale_main(dir, upstream \\ %{}) do
    root = repo!(dir, %{"old" => %{tasks: tasks(["1.1 Old"])}})
    remote = Path.join(dir, "remote.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", remote])
    git!(root, ["remote", "add", "origin", remote])
    git!(root, ["push", "-q", "origin", "main", "main:green"])
    git!(root, ["branch", "-q", "--set-upstream-to=origin/main", "main"])

    write!(root, "openspec/changes/c/tasks.md", tasks(["1.1 One"]))
    write!(root, "openspec/changes/c/proposal.md", "# c\n")
    write!(root, "openspec/changes/c/.openspec.yaml", "schema: lagrange\nblast_radius: coupled\n")
    Enum.each(upstream, fn {path, text} -> write!(root, path, text) end)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "add c"])
    git!(root, ["push", "-q", "origin", "main"])
    up = Git.commit(root, "HEAD")
    git!(root, ["reset", "-q", "--hard", "HEAD~1"])
    git!(root, ["fetch", "-q", "origin", "green:refs/remotes/origin/green"])
    {root, up}
  end

  @tag scenario: "coding-loop/FR-1504/S1"
  test "a stale local base moves to its upstream before the start point", %{dir: dir} do
    {root, up} = stale_main(dir)
    test = self()

    step = %{
      write: %{"lib/a.ex" => "a"},
      run: fn r -> send(test, {:has_c?, File.dir?(Path.join(r.cwd, "openspec/changes/c"))}) end
    }

    out =
      capture_io(fn ->
        assert {{:ok, :converged, _}, _} = run_loop(root, ["c"], [step], base: "main")
      end)

    refute out =~ "starts from origin/green"
    assert Git.commit(root, "main") == up
    assert_received {:has_c?, true}
  end

  @tag scenario: "coding-loop/FR-1504/S2"
  test "a moved mix.lock gets its dependencies and the run restarts on them", %{dir: dir} do
    {root, up} = stale_main(dir, %{"mix.lock" => "%{\"jason\": 2}\n"})
    test = self()

    out =
      capture_io(fn ->
        assert :restarted =
                 Lagrange.Loop.Runner.run(root, ["c"],
                   preflight: false,
                   base: "main",
                   deps_get: fn r ->
                     send(test, {:deps_get, File.read!(Path.join(r, "mix.lock"))})
                     :ok
                   end,
                   restart: fn -> :restarted end
                 )
      end)

    assert_received {:deps_get, "%{\"jason\": 2}\n"}
    assert out =~ "mix deps.get ran and the run restarts on the new dependencies"
    assert Git.commit(root, "main") == up
  end

  @tag scenario: "coding-loop/FR-1504/S2"
  test "a failed deps.get leaves the base where it was and refuses", %{dir: dir} do
    {root, _up} = stale_main(dir, %{"mix.lock" => "%{\"jason\": 2}\n"})
    old = Git.commit(root, "main")

    capture_io(fn ->
      assert {:refused, [reason]} =
               Lagrange.Loop.Runner.run(root, ["c"],
                 preflight: false,
                 base: "main",
                 deps_get: fn _ -> {:error, "** (Mix) no such package jason"} end,
                 restart: fn -> flunk("restarted after a failed deps.get") end
               )

      assert reason =~ "mix deps.get failed and main stays at #{String.slice(old, 0, 12)}"
      assert reason =~ "no such package jason"
    end)

    assert Git.commit(root, "main") == old
    refute File.exists?(Path.join(root, "mix.lock"))
  end
end
