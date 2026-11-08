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
    git!(dir, ["init", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    git!(lane, ["checkout", "-q", "-b", "lane/c"])
    {remote, lane}
  end

  defp claim_ref(remote, change),
    do: git!(Path.dirname(remote), ["--git-dir", remote, "for-each-ref", "refs/claims/#{change}"])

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
end
