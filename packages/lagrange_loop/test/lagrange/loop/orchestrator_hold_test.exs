defmodule Lagrange.Loop.OrchestratorHoldTest do
  # protects: coding-loop/FR-547 orchestrator holds live in the loop store
  # with a lift the watch tests, and status shows each with its age.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  require Ash.Query

  alias Lagrange.Loop.{HoldLift, Orchestrator, Status}
  alias Lagrange.Loop.Store.Hold

  defp fixture(dir) do
    root = repo!(dir, %{"alpha" => %{tasks: tasks(["1.1 One"])}}, config: "[]")
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp active(root) do
    Hold |> Ash.Query.for_read(:active) |> Ash.Query.filter(repo_root == ^root) |> Ash.read!()
  end

  defp hold!(root, lifts, opts \\ []) do
    Ash.Seed.seed!(Hold, %{
      repo_root: root,
      target: "change:alpha",
      reason: Keyword.get(opts, :reason, "paused: waits"),
      by: Keyword.get(opts, :by, "orchestrator"),
      lifts: lifts,
      inserted_at: Keyword.get(opts, :at, DateTime.utc_now())
    })
  end

  @tag scenario: "coding-loop/FR-547/S1"
  test "a hold needs a lift the loop understands", %{dir: dir} do
    root = fixture(dir)

    error =
      assert_raise Mix.Error, fn ->
        loop!(root, ["pause", "--change", "alpha", "--lifts", "when it looks fine"])
      end

    for form <- ["landed:", "handed_back:", "at:", "person:"], do: assert(error.message =~ form)
    assert active(root) == []

    assert loop!(root, ["pause", "--change", "alpha", "--lifts", "handed_back:alpha"]) =~
             "held until handed_back:alpha"

    assert [%{target: "change:alpha", lifts: "handed_back:alpha"}] = active(root)
  end

  @tag scenario: "coding-loop/FR-547/S2"
  test "the watch lifts a met condition", %{dir: dir} do
    root = fixture(dir)
    now = DateTime.utc_now()
    lane = hold!(root, "handed_back:alpha")
    timed = hold!(root, "at:" <> DateTime.to_iso8601(DateTime.add(now, -3600)))
    person = hold!(root, "person:operator sends files")

    {:ok, _} =
      Orchestrator.put(root, "lane", "alpha", "lane/alpha", person: "ann", state: "handed_back")

    lifted = HoldLift.lift(root, "main", now: now)

    assert Enum.sort(Enum.map(lifted, & &1.id)) == Enum.sort([lane.id, timed.id])
    assert Enum.all?(lifted, &(&1.lifted_by == "watch"))
    assert [%{id: id}] = active(root)
    assert id == person.id

    assert File.read!(Path.expand("../../../lib/lagrange/loop/watch.ex", __DIR__)) =~
             "HoldLift.lift(root, base"
  end

  @tag scenario: "coding-loop/FR-547/S3"
  test "status shows each hold", %{dir: dir} do
    root = fixture(dir)

    hold!(root, "person:operator sends files",
      reason: "paused: waits on the files",
      at: DateTime.add(DateTime.utc_now(), -2 * 86_400 - 60)
    )

    [line] = String.split(Status.report(root), "\n") |> Enum.filter(&(&1 =~ "change:alpha"))
    assert line =~ "paused: waits on the files"
    assert line =~ "person:operator sends files"
    assert line =~ "orchestrator"
    assert line =~ "2d"
  end

  @tag scenario: "coding-loop/FR-547/S4"
  test "the skill keeps no holds file" do
    text =
      Path.join(Lagrange.Loop.State.skill(), "**/*.md")
      |> Path.wildcard()
      |> Enum.map_join("\n", &File.read!/1)

    assert text =~ ~r/pause --change NAME --lifts COND/
    assert text =~ ~r/`claim CHANGE`|`claim`/
    refute text =~ ~r/outside the repository/
    refute text =~ ~r/holds register|in the register/i
  end
end
