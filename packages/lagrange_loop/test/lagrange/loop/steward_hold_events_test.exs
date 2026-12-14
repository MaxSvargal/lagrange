defmodule Lagrange.Loop.StewardHoldEventsTest do
  # protects: a hold waits for a named event instead of a person's resume,
  # and a hold that says a lane runs the change, in the loop's store or in
  # the change's `hold:`, is lifted by the next tick once that lane's
  # branch is on the base, so a stopped lane never leaves the loop idle.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Status
  alias Lagrange.Loop.Steward.HoldEvents
  alias Lagrange.Loop.Store.Hold

  @incident "lane rsmix2-1211 on 178 runs it; lifted at its landing"

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, []) end) end)
  end

  defp active(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.read!()
    |> Enum.filter(&(&1.repo_root == root))
  end

  defp lifted(root) do
    Hold |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and &1.lifted_at != nil))
  end

  defp hold!(root, reason, extra \\ %{}) do
    Ash.create!(
      Hold,
      Map.merge(
        %{
          repo_root: root,
          target: "change:c",
          reason: reason,
          by: "orchestrator",
          lifts: "resume --change c"
        },
        extra
      ),
      action: :place
    )
  end

  defp branch!(root, branch) do
    git!(root, ["checkout", "-q", "-b", branch])
    git!(root, ["commit", "-q", "--allow-empty", "-m", "work on #{branch}"])
    git!(root, ["checkout", "-q", "main"])
  end

  defp land!(root, branch) do
    git!(root, ["merge", "-q", "--no-ff", "-m", "Merge #{branch}: its work", branch])
  end

  describe "the lane branches a hold's text names" do
    for {text, branches} <- [
          {@incident, ["lane/rsmix2-1211"]},
          {"lanes a-1211/b-1211 run it; lifted at their landing", ["lane/a-1211", "lane/b-1211"]},
          {"lane/lgholds-1212 runs it", ["lane/lgholds-1212"]},
          {"paused: lane x2 runs it", ["lane/x2"]},
          {"waiting for the owner's review", []},
          {"the lane decides later", []}
        ] do
      test "#{inspect(text)}" do
        assert HoldEvents.branches(unquote(text)) == unquote(branches)
      end
    end
  end

  @tag scenario: "coding-loop/FR-906/S1"
  test "a hold waits for a lane's done marker and status says it is unmet", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    loop!(root, [
      "pause",
      "--entry",
      "lane/a",
      "--until-event",
      "lane:kitclose:done",
      "--then",
      "requeue lane/a",
      "--by",
      "orchestrator",
      "--reason",
      "accept first"
    ])

    assert [hold] = active(root)
    assert hold.target == "entry:lane/a"
    assert hold.event == "lane:kitclose:done"
    assert hold.act == "requeue lane/a"

    assert Status.report(root) =~
             "entry:lane/a: set by orchestrator: accept first; lifts on lane:kitclose:done (unmet), then requeue lane/a"
  end

  @tag scenario: "coding-loop/FR-906/S2"
  test "an event that does not parse places nothing", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    error =
      assert_raise Mix.Error, fn ->
        loop!(root, [
          "pause",
          "--draft",
          "x",
          "--until-event",
          "landed-soon:x",
          "--by",
          "orchestrator"
        ])
      end

    assert error.mix == 2

    for kind <- ["on-base:", "verdict:", "lane:", "archived:", "item:"],
        do: assert(error.message =~ kind)

    assert active(root) == []
  end

  @tag scenario: "coding-loop/FR-906/S3"
  test "an event hold needs no time or load flag", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    loop!(root, [
      "pause",
      "--unprioritized",
      "--by",
      "orchestrator",
      "--until-event",
      "archived:c",
      "--reason",
      "wait"
    ])

    assert [%{target: "unprioritized", event: "archived:c"}] = active(root)
  end

  @tag scenario: "coding-loop/FR-906/S1"
  test "an on-base hold not yet met keeps the value it read", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    branch!(root, "lane/q")

    loop!(root, [
      "pause",
      "--change",
      "c",
      "--until-event",
      "on-base:lane/q",
      "--by",
      "orchestrator"
    ])

    tick(root)

    assert [hold] = active(root)
    assert hold.event_value =~ "not on base"
    assert Status.report(root) =~ "lifts on on-base:lane/q (#{hold.event_value})"

    land!(root, "lane/q")
    tick(root)

    assert active(root) == []
    assert [%{lifted_by: "watch: on-base:lane/q"}] = lifted(root)
  end

  test "the incident's hold is lifted on the next tick once its lane is on main", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    branch!(root, "lane/rsmix2-1211")
    hold!(root, "paused: " <> @incident)

    assert tick(root).start == []
    assert [_] = active(root)

    land!(root, "lane/rsmix2-1211")

    assert tick(root).start == [["c"]]
    assert active(root) == []
    assert [%{lifted_by: "watch: on-base:lane/rsmix2-1211"}] = lifted(root)
  end

  test "a lane whose branch was deleted after its merge lifts its hold", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    branch!(root, "lane/gone-1211")
    land!(root, "lane/gone-1211")
    git!(root, ["branch", "-q", "-D", "lane/gone-1211"])
    hold!(root, "lane gone-1211 runs it")

    tick(root)

    assert active(root) == []
  end

  test "a hold on two lanes stands until both have landed", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    branch!(root, "lane/a-1211")
    branch!(root, "lane/b-1211")
    hold!(root, "lanes a-1211/b-1211 run it")
    land!(root, "lane/a-1211")

    tick(root)
    assert [_] = active(root)

    land!(root, "lane/b-1211")
    tick(root)
    assert [%{lifted_by: "watch: on-base:lane/a-1211 on-base:lane/b-1211"}] = lifted(root)
  end

  test "a change's hold: naming a landed lane no longer holds it", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\nhold: #{@incident}\n")})
    branch!(root, "lane/rsmix2-1211")

    assert tick(root).start == []
    assert [%{by: "file"}] = active(root)

    land!(root, "lane/rsmix2-1211")

    assert tick(root).start == [["c"]]
    assert active(root) == []
    assert [%{lifted_by: "watch: on-base:lane/rsmix2-1211"}] = lifted(root)
  end
end
