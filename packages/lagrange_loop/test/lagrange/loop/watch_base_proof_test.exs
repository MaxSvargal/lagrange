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
end
