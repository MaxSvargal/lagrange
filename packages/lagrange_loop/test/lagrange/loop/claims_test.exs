defmodule Lagrange.Loop.ClaimsTest do
  # protects: several orchestrators drive one product loop and dispatch
  # nothing twice: a lane's claim keeps the watch off a change, the watch
  # claims what it starts so a lane's claim is refused, and the watch's
  # claim ends with its loop.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Claims
  alias Lagrange.Loop.Store.Loop

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    git!(lane, ["checkout", "-q", "-b", "lane/c"])
    {remote, lane}
  end

  defp claim_ref(remote, change),
    do: git!(Path.dirname(remote), ["--git-dir", remote, "for-each-ref", "refs/claims/#{change}"])

  defp plant!(dir, remote, change, branch, host, root, hours_ago, pid \\ nil) do
    time = DateTime.utc_now() |> DateTime.add(-hours_ago * 3600, :second) |> DateTime.to_iso8601()
    file = Path.join(dir, "blob-#{change}")
    lines = [branch, host, root, time, "n#{change}"] ++ if(pid, do: [pid], else: [])
    File.write!(file, Enum.join(lines, "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  defp claim_text(remote, change),
    do:
      git!(Path.dirname(remote), ["--git-dir", remote, "cat-file", "-p", "refs/claims/#{change}"])

  defp host, do: System.cmd("hostname", []) |> elem(0) |> String.trim()

  defp mix_loop(dir, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  @tag scenario: "coding-loop/FR-241/S1"
  test "a lane's claim keeps the watch off the change and names the holder", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {_remote, lane} = shared!(dir, root)

    mix_loop(lane, ["claim", "c"])

    decision = tick(root)

    assert decision.start == []
    refute_received {:started, _, _, _}
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "claim held by lane/c on "
    assert Enum.any?(Lagrange.Loop.Inbox.items(root), &(&1.change == "c" and &1.reason == reason))
  end

  @tag subject: "coding-loop/FR-402/the-claim-ref-holds-the-lock-list"
  test "a claim ref holds the change's lock list, and a holder that claims again refreshes it", %{
    dir: dir
  } do
    named = %{tasks: tasks(["1.1 Edit `ops/lib/a.ex`"])}
    root = repo!(dir, %{"c" => planned("status: approved\n", named)})
    {remote, lane} = shared!(dir, root)

    mix_loop(lane, ["claim", "c"])
    assert claim_text(remote, "c") =~ ~r"\n\d+\n(?:[0-9a-f]*\n){0,2}path:ops/lib/a.ex\z"

    assert [%{change: "c", holder: "lane/c on " <> _, locks: ["path:ops/lib/a.ex"]}] =
             Claims.live(root)

    write!(lane, "openspec/changes/c/tasks.md", tasks(["1.1 Edit `ops/lib/b.ex`"]))
    mix_loop(lane, ["claim", "c"])
    assert [%{locks: ["path:ops/lib/b.ex"]}] = Claims.live(root)
  end

  @tag scenario: "coding-loop/FR-241/S2"
  test "the watch claims what it starts and a lane's claim is refused naming the loop", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], _}
    assert claim_ref(remote, "c") =~ "refs/claims/c"

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["claim", "c"]) end
    assert error.message =~ "claimed by #{Claims.loop(root)} on "
  end

  @tag scenario: "coding-loop/FR-241/S3"
  test "the watch's claim ends with its loop", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, _lane} = shared!(dir, root)

    tick(root)
    assert claim_ref(remote, "c") != ""

    [loop] = Loop |> Ash.read!() |> Enum.filter(&(&1.repo_root == root))
    Ash.update!(loop, %{outcome: :converged}, action: :finish)
    tick(root)

    assert claim_ref(remote, "c") == ""
  end

  @tag scenario: "coding-loop/FR-241/S1"
  test "a lane releases its own claim and the watch starts the change", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)

    mix_loop(lane, ["claim", "c"])
    mix_loop(lane, ["release", "c"])

    assert claim_ref(remote, "c") == ""
    assert tick(root).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-241/S4"
  test "a plan run honours a claim and starts once the lane releases it", %{dir: dir} do
    root = repo!(dir, %{"c" => unplanned("status: approved\n")}, config: "[plan_approval: :auto]")
    {remote, lane} = shared!(dir, root)

    mix_loop(lane, ["claim", "c"])
    decision = tick(root)

    assert decision.plan == []
    refute_received {:started, "plan", _, _}
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "claim held by lane/c on "

    mix_loop(lane, ["release", "c"])

    assert tick(root).plan == ["c"]
    assert_received {:started, "plan", ["c"], _}
    assert claim_text(remote, "c") =~ Claims.loop(root)
    tick(root)
    assert claim_text(remote, "c") =~ Claims.loop(root)
  end

  @tag scenario: "coding-loop/FR-241/S5"
  test "a claim whose holder is gone is taken, and a forced release drops another's", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/old", host(), lane, 2)
    plant!(dir, remote, "d", "lane/x", "elsewhere-host", "/elsewhere", 2)

    mix_loop(lane, ["claim", "c"])
    assert claim_text(remote, "c") =~ "lane/c\n"

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["claim", "d"]) end
    assert error.message =~ "lane/x on elsewhere-host"

    mix_loop(lane, ["release", "--force", "d"])
    assert_received {:mix_shell, :info, ["dropped " <> _ = said]}
    assert said =~ "lane/x on elsewhere-host"
    assert claim_ref(remote, "d") == ""
  end

  @tag scenario: "coding-loop/FR-241/S5"
  test "a forced release drops another's claim from a detached HEAD, a plain one is refused", %{
    dir: dir
  } do
    root = repo!(dir, %{"d" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "d", "lane/x", "elsewhere-host", "/elsewhere", 30)
    git!(lane, ["checkout", "-q", "--detach"])

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["release", "d"]) end
    assert error.message =~ "detached HEAD"
    assert claim_ref(remote, "d") != ""

    mix_loop(lane, ["release", "--force", "d"])
    assert_received {:mix_shell, :info, ["dropped " <> _ = said]}
    assert said =~ "lane/x on elsewhere-host"
    assert claim_ref(remote, "d") == ""
  end

  @tag scenario: "coding-loop/FR-241/S6"
  test "an unanswered remote and a detached HEAD take no claim", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)
    deaf = Path.join(dir, "deaf")
    git!(dir, ["clone", "-q", "-o", "server", remote, deaf])
    git!(deaf, ["checkout", "-q", "-b", "lane/deaf"])
    git!(deaf, ["remote", "set-url", "server", Path.join(dir, "gone.git")])
    git!(lane, ["checkout", "-q", "--detach"])

    error = assert_raise Mix.Error, fn -> mix_loop(deaf, ["claim", "c"]) end
    assert error.message =~ "no claim taken: remote did not answer"

    error = assert_raise Mix.Error, fn -> mix_loop(deaf, ["release", "c"]) end
    assert error.message =~ "no claim dropped: remote did not answer"

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["claim", "c"]) end
    assert error.message =~ "detached HEAD"
    assert claim_ref(remote, "c") == ""
  end

  @tag scenario: "coding-loop/FR-241/S8"
  test "a loop claim whose watch has ended is taken, and one whose watch runs is refused", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    {remote, lane} = shared!(dir, root)
    {ended, 0} = System.cmd("sh", ["-c", "echo $$"])
    plant!(dir, remote, "c", Claims.loop(root), host(), root, 2, String.trim(ended))
    plant!(dir, remote, "d", Claims.loop(root), host(), root, 2, System.pid())

    mix_loop(lane, ["claim", "c"])
    assert claim_text(remote, "c") =~ "lane/c\n"

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["claim", "d"]) end
    assert error.message =~ "claimed by #{Claims.loop(root)} on "
  end

  @tag scenario: "coding-loop/FR-241/S9"
  test "a lapsed claim the remote refuses to replace returns its holder once", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/old", host(), lane, 2)
    hook = Path.join([remote, "hooks", "update"])
    zero = String.duplicate("0", 40)
    File.write!(hook, "#!/bin/sh\n[ \"$2\" = #{zero} ] || [ \"$3\" = #{zero} ] || exit 1\n")
    File.chmod!(hook, 0o755)

    claim = Task.async(fn -> Claims.claim(lane, "c", "lane/c") end)

    assert {:taken, "lane/old on " <> _} = Task.await(claim, 20_000)
    assert claim_text(remote, "c") =~ "lane/old\n"
  end
end
