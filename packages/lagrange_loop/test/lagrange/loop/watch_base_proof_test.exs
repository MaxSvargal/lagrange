defmodule Lagrange.Loop.WatchBaseProofTest do
  # protects: coding-loop/FR-260 the watch starts no code loop while the
  # commit it would start from is being proved, so no seat waits on it.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Git, HostProfile, TurnSlots}

  @tag scenario: "coding-loop/FR-260/S5"
  test "a base being proved holds the start and names the prover", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    sha = Git.commit(root, "main")
    hold = root |> HostProfile.load!() |> HostProfile.proofs_dir() |> Path.join(sha)
    assert TurnSlots.take_one(hold) == hold

    decision = tick(root)

    assert decision.start == []
    refute_received {:started, _, _, _}
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)

    assert reason ==
             "the base #{String.slice(sha, 0, 8)} is being proved by another loop's preflight"

    File.rm!(hold)

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], _}
  end

  @tag scenario: "coding-loop/FR-260/S7"
  test "one line per unproven start commit starts in a tick", %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    sha = Git.commit(root, "main")

    decision = tick(root)

    assert decision.start == [["c"]]
    assert {"d", reason} = List.keyfind(decision.waiting, "d", 0)
    assert reason == "the base #{String.slice(sha, 0, 8)} is being proved by c's loop first"
  end

  @tag scenario: "coding-loop/FR-260/S7"
  test "a proven start commit starts every ready line", %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    git!(root, ["update-ref", "refs/remotes/origin/green", "main"])

    assert tick(root).start == [["c"], ["d"]]
  end
end
