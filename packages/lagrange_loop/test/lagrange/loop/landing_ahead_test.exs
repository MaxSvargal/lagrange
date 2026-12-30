# protects: coding-loop/FR-1546 a landing prepush accepts a base ahead of the mirror only by this loop's unpushed landings
defmodule Lagrange.Loop.LandingAheadTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Event

  defp spec_text(req) do
    """
    ## ADDED Requirements

    ### Requirement: `#{req}` - a level

    The app SHALL keep a level.

    #### Scenario: kept {##{req}/S1}
    - **WHEN** an item is saved
    - **THEN** its level is kept
    """
  end

  defp change(n) do
    planned("status: approved\n", %{
      tasks: tasks(["1.1 Edit `lib/c#{n}.ex` {tokens: 1000}"]),
      spec: spec_text("x/FR-#{200 + n}"),
      radius: "coupled"
    })
  end

  # A loop checkout whose repository names no `push:` and whose landings pass
  # a prepush that holds the base to its mirror; `main` tracks the mirror.
  defp world(dir) do
    root =
      repo!(Path.join(dir, "loop"), %{"one" => change(1), "two" => change(2)},
        config: "[finish_gate: \"prepush\"]"
      )

    origin = Path.join(dir, "origin.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(root, ["remote", "add", "origin", origin])
    git!(root, ["push", "-q", "-u", "origin", "main"])
    git!(root, ["switch", "-q", "--detach"])
    {root, origin}
  end

  defp prepush(wt, "prepush", _base, opts) do
    ahead_ok = {"GATEHOUSE_MIRROR_AHEAD_OK", "1"} in Keyword.get(opts, :env, [])

    case Gatehouse.Base.mirror(wt, ahead_ok: ahead_ok) do
      {:ok, _} ->
        check(wt)

      {:error, why} ->
        red = %{step: "base", file: "main", line: 1, message: why, fix: "push", owner: :agent}
        Map.merge(check(wt), %{findings: [red], passed: false, failing: ["base"]})
    end
  end

  defp prepush(wt, _gate, _base, _opts), do: check(wt)

  defp land(root, change, n) do
    {{:ok, outcome, _loop}, _} =
      run_loop(root, [change], List.duplicate(%{write: %{"lib/c#{n}.ex" => "ok #{n}"}}, 3),
        review: [verdict("pass")],
        check: &prepush/4
      )

    {outcome, git!(root, ["rev-parse", "refs/heads/main"])}
  end

  defp landed, do: for(%{kind: "landed", data: data} <- Ash.read!(Event), do: data["pushed"])

  @tag scenario: "coding-loop/FR-1546/S1"
  test "the next landing passes over an unpushed one and carries it to the mirror", %{dir: dir} do
    {root, origin} = world(dir)
    {:converged, first} = land(root, "one", 1)
    assert landed() == [false]
    refute git!(origin, ["rev-parse", "main"]) == first

    File.write!(LagrangeTestKit.Env.get("LAGRANGE_LOOP_HOST"), "[push: true]")
    assert {:converged, second} = land(root, "two", 2)

    assert Enum.sort(landed()) == [false, true]
    assert git!(origin, ["rev-parse", "main"]) == second
    assert git!(origin, ["merge-base", first, "main"]) == first
  end

  @tag scenario: "coding-loop/FR-1546/S2"
  test "a hand commit on the base refuses the landing", %{dir: dir} do
    {root, origin} = world(dir)
    {:converged, _first} = land(root, "one", 1)

    hand = Path.join(dir, "hand")
    git!(root, ["worktree", "add", "-q", hand, "main"])
    File.write!(Path.join(hand, "hand.txt"), "by hand")
    git!(hand, ["add", "-A"])
    git!(hand, ["commit", "-q", "-m", "by hand"])
    git!(root, ["worktree", "remove", "--force", hand])

    old = git!(origin, ["rev-parse", "main"])
    File.write!(LagrangeTestKit.Env.get("LAGRANGE_LOOP_HOST"), "[push: true]")
    assert {:waiting, _} = land(root, "two", 2)

    assert landed() == [false]
    assert git!(origin, ["rev-parse", "main"]) == old
  end
end
