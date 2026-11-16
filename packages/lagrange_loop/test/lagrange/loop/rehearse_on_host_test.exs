# protects: coding-loop/FR-473 `mix lagrange.loop rehearse CHANGE --on HOST` pushes only the lane to the host's
# mirror, runs `lagrange-rehearse` there, fast-forwards the lane to the one commit of `rehearsal.txt` it made and
# exits with the rehearsal's status, leaving the mirror's main as it was
defmodule Lagrange.Loop.RehearseOnHostTest do
  # async: false, as the task's test changes the working directory.
  use ExUnit.Case, async: false

  import Lagrange.Loop.Case, only: [git!: 2, write!: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.RehearseOnHost

  @host %{name: "server", ssh: "dev1@loop.test", remote: "server", repo: "demo"}

  # A mirror with main and the lane, and the person's checkout on the lane with `server` its remote.
  defp lane!(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    root = Path.join(dir, "checkout")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    write!(root, "README", "demo\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    commit!(root, "base")
    git!(root, ["checkout", "-q", "-b", "lane/x"])
    write!(root, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["add", "-A"])
    commit!(root, "lane")
    git!(root, ["remote", "add", "server", mirror])
    git!(root, ["push", "-q", "server", "main"])
    %{root: root, mirror: mirror, host: Path.join(dir, "host")}
  end

  defp commit!(root, message),
    do: git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", message])

  defp refs(mirror),
    do: git!(mirror, ["for-each-ref", "--format=%(refname) %(objectname)"])

  # The loop host: `ssh` runs `lagrange-rehearse REPO LANE CHANGE...` as the role file does, in a clone of the
  # mirror, and `converged?` false makes the turn fail; every other command runs here.
  defp host_cmd(lane, converged? \\ true) do
    fn
      "ssh", ["-o", "BatchMode=yes", "dev1@loop.test", line] ->
        send(self(), {:ssh, line})
        ["lagrange-rehearse", "demo", branch | changes] = String.split(line)
        clone = lane.host

        if !File.dir?(clone),
          do: git!(Path.dirname(lane.mirror), ["clone", "-q", lane.mirror, clone])

        git!(clone, [
          "fetch",
          "-q",
          "origin",
          "+refs/heads/#{branch}:refs/remotes/origin/#{branch}"
        ])

        git!(clone, ["checkout", "-q", "-f", "-B", branch, "origin/#{branch}"])

        if converged? do
          for c <- changes,
              do: write!(clone, "openspec/changes/#{c}/rehearsal.txt", "outcome: converged\n")

          git!(clone, ["add", "-A"])
          commit!(clone, "#{Enum.join(changes, " ")}: rehearsal on the host")
          git!(clone, ["push", "-q", "origin", "HEAD:refs/heads/#{branch}"])
          {"rehearsed\ncommit #{String.trim(git!(clone, ["rev-parse", "HEAD"]))}\n", 0}
        else
          {"the rehearsal turn did not converge\nrehearsal abc failed with 1\n", 1}
        end

      command, args ->
        System.cmd(command, args, stderr_to_stdout: true)
    end
  end

  @tag scenario: "coding-loop/FR-473/S1"
  test "a lane rehearsed on the host gains one commit of rehearsal.txt, and only the lane moves",
       %{
         tmp_dir: dir
       } do
    lane = lane!(dir)
    before = String.trim(git!(lane.root, ["rev-parse", "HEAD"]))
    mirror_before = refs(lane.mirror)

    assert {:ok, head, out} =
             RehearseOnHost.run(lane.root, ["c"], @host, host_cmd: host_cmd(lane))

    assert out =~ "rehearsed"
    assert_received {:ssh, "lagrange-rehearse demo lane/x c"}
    assert String.trim(git!(lane.root, ["rev-parse", "HEAD"])) == head
    assert String.trim(git!(lane.root, ["rev-parse", "HEAD^"])) == before

    assert String.trim(git!(lane.root, ["diff", "--name-only", before, head])) ==
             "openspec/changes/c/rehearsal.txt"

    assert File.read!(Path.join(lane.root, "openspec/changes/c/rehearsal.txt")) =~ "converged"

    assert refs(lane.mirror) ==
             Enum.join(
               Enum.sort(["refs/heads/lane/x #{head}" | String.split(mirror_before, "
")]),
               "
"
             )
  end

  @tag scenario: "coding-loop/FR-473/S2"
  test "the host mirror's main stays put, converged or not, and a red rehearsal is its status", %{
    tmp_dir: dir
  } do
    lane = lane!(dir)
    main = String.trim(git!(lane.mirror, ["rev-parse", "refs/heads/main"]))
    before = String.trim(git!(lane.root, ["rev-parse", "HEAD"]))

    assert {:error, 1, text} =
             RehearseOnHost.run(lane.root, ["c"], @host, host_cmd: host_cmd(lane, false))

    assert text =~ "did not converge"
    assert String.trim(git!(lane.mirror, ["rev-parse", "refs/heads/main"])) == main
    assert String.trim(git!(lane.root, ["rev-parse", "HEAD"])) == before

    assert {:ok, _head, _out} =
             RehearseOnHost.run(lane.root, ["c"], @host, host_cmd: host_cmd(lane))

    assert String.trim(git!(lane.mirror, ["rev-parse", "refs/heads/main"])) == main
  end

  test "a checkout on main is no lane, and nothing is pushed", %{tmp_dir: dir} do
    lane = lane!(dir)
    git!(lane.root, ["checkout", "-q", "main"])
    mirror_before = refs(lane.mirror)

    assert {:error, 2, text} =
             RehearseOnHost.run(lane.root, ["c"], @host, host_cmd: host_cmd(lane))

    assert text =~ "lane branch"
    refute_received {:ssh, _}
    assert refs(lane.mirror) == mirror_before
  end

  describe "resolve/2" do
    test "names the loop host of handback: by its remote or its account, never by its address", %{
      tmp_dir: dir
    } do
      write!(dir, ".gatehouse.exs", """
      [handback: [host: "dev1@10.0.0.5", path: "/home/dev1/prepush/demo", remote: "server"]]
      """)

      assert {:ok, %{ssh: "dev1@10.0.0.5", remote: "server", repo: "demo"}} =
               RehearseOnHost.resolve(dir, "server")

      assert {:ok, %{ssh: "dev1@10.0.0.5"}} = RehearseOnHost.resolve(dir, "dev1")
      assert {:error, text} = RehearseOnHost.resolve(dir, "10.0.0.5")
      assert text =~ "server"
    end

    test "with no loop host in handback:, says so", %{tmp_dir: dir} do
      assert {:error, text} = RehearseOnHost.resolve(dir, "server")
      assert text =~ "handback"
    end
  end

  test "the task's --on refuses a name no loop host carries, with the names it knows", %{
    tmp_dir: dir
  } do
    write!(dir, ".gatehouse.exs", """
    [handback: [host: "dev1@10.0.0.5", path: "/home/dev1/prepush/demo", remote: "server"]]
    """)

    error =
      assert_raise Mix.Error, fn ->
        File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(["rehearse", "c", "--on", "nowhere"]) end)
      end

    assert error.message =~ "no loop host is named nowhere"
    assert error.message =~ "server or dev1"
    assert error.mix == 2
  end
end
