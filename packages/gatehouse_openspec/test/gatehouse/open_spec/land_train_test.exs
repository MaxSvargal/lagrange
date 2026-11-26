defmodule Gatehouse.OpenSpec.LandTrainTest do
  # protects: coding-loop/FR-849 - lanes green during a flight ride the next train, formed from the queue
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land.Train

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @now ~U[2026-11-26 12:00:00Z]

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    put(main, "lib/x.ex", "x\n")
    git_init(main)
    commit(main, "init")
    {:ok, dir: dir, main: main}
  end

  # A branch `lane/NAME` off main with one commit writing `file`.
  defp lane(main, name, file \\ nil, body \\ nil) do
    git(main, ["branch", "lane/" <> name, "main"])
    path = Path.join([main, "..", "wt-" <> name]) |> Path.expand()
    git(main, ["worktree", "add", "-q", path, "lane/" <> name])
    put(path, file || name <> ".txt", body || name <> "\n")
    commit(path, "Add " <> name)
    {head, 0} = System.cmd("git", ["-C", path, "rev-parse", "HEAD"])
    git(main, ["worktree", "remove", path])
    String.trim(head)
  end

  defp entry(name, head, ago_s, extra \\ %{}) do
    Map.merge(
      %{
        "branch" => "lane/" <> name,
        "head" => head,
        "queued" => @now |> DateTime.add(-ago_s) |> DateTime.to_iso8601()
      },
      extra
    )
  end

  defp merged(worktree) do
    {out, 0} = System.cmd("git", ~w(log --merges --reverse --format=%s), cd: worktree)
    String.split(out, "\n", trim: true)
  end

  defp settings(overrides \\ []),
    do: Map.merge(Train.settings([]), Map.new(overrides))

  @tag scenario: "coding-loop/FR-849/S1"
  test "three lanes queued during a flight make one train, merged in order, with one prepush",
       %{main: main, dir: dir} do
    entries =
      for {name, ago} <- [{"a", 900}, {"b", 700}, {"c", 400}],
          do: entry(name, lane(main, name), ago)

    assert Train.due?(entries, @now, settings())
    {taken, rest} = Train.pick(entries, settings())
    assert rest == []

    {:ok, train} =
      Train.form(main, taken, base: "main", name: "t1", dir: Path.join(dir, "trains"))

    assert Enum.map(train.merged, & &1["branch"]) == ~w(lane/a lane/b lane/c)
    assert train.held == []
    assert merged(train.worktree) == for(n <- ~w(a b c), do: "Merge lane/#{n} into train/t1")

    {:ok, proofs} = Agent.start_link(fn -> 0 end)
    prove = fn _entries -> Agent.update(proofs, &(&1 + 1)) && :green end

    result = Train.drain(entries, settings(), prove: prove, land: fn _ -> :ok end)
    assert Agent.get(proofs, & &1) == 1
    assert Enum.map(result.landed, & &1["branch"]) == ~w(lane/a lane/b lane/c)
  end

  @tag scenario: "coding-loop/FR-849/S2"
  test "the settle window holds a burst until the newest entry settles", %{main: main} do
    entries = [entry("a", lane(main, "a"), 400), entry("b", lane(main, "b"), 100)]
    s = settings(settle_s: 300, max_wait_s: 1200)

    refute Train.due?(entries, @now, s)
    assert Train.due?(entries, DateTime.add(@now, 200), s)
    assert {[_, _], []} = Train.pick(entries, s)
  end

  @tag scenario: "coding-loop/FR-849/S3"
  test "the maximum wait bounds a trickle", %{main: main} do
    entries = [entry("a", lane(main, "a"), 1250), entry("b", lane(main, "b"), 30)]
    s = settings(settle_s: 300, max_wait_s: 1200)

    assert Train.due?(entries, @now, s)
    assert {[_, _], []} = Train.pick(entries, s)
  end

  test "an empty queue is never due" do
    refute Train.due?([], @now, settings())
  end

  # SCR-002 of keep-one-train-in-flight (proposed): at most `max_lanes`,
  # approvals first, merged in queue order; the rest keep their places.
  test "a train takes three entries, approvals first, and the rest stay queued", %{main: main} do
    entries =
      for {name, ago} <- [{"a", 2000}, {"b", 1900}, {"c", 1800}, {"d", 1700}, {"e", 1600}] do
        extra = if name == "d", do: %{"approve" => ["x"]}, else: %{}
        entry(name, "0000000#{name}", ago, extra)
      end

    {taken, rest} = Train.pick(entries, settings(max_lanes: 3))
    assert Enum.map(taken, & &1["branch"]) == ~w(lane/a lane/b lane/d)
    assert Enum.map(rest, & &1["branch"]) == ~w(lane/c lane/e)

    assert Enum.map(rest, & &1["queued"]) == [
             Enum.at(entries, 2)["queued"],
             Enum.at(entries, 4)["queued"]
           ]

    _ = main
  end

  test "a conflicting entry leaves the train with its paths, the others merge", %{
    main: main,
    dir: dir
  } do
    a = entry("a", lane(main, "a", "lib/x.ex", "a\n"), 900)
    b = entry("b", lane(main, "b", "lib/x.ex", "b\n"), 800)
    c = entry("c", lane(main, "c"), 700)

    {:ok, train} =
      Train.form(main, [a, b, c], base: "main", name: "t2", dir: Path.join(dir, "trains"))

    assert Enum.map(train.merged, & &1["branch"]) == ~w(lane/a lane/c)
    assert [%{entry: %{"branch" => "lane/b"}, paths: ["lib/x.ex"]}] = train.held
    assert {_, 0} = System.cmd("git", ~w(diff --quiet HEAD), cd: train.worktree)
  end

  test "a train of no entry leaves no worktree and no branch", %{main: main, dir: dir} do
    a = entry("a", lane(main, "a", "lib/x.ex", "a\n"), 900)
    put(main, "lib/x.ex", "main\n")
    commit(main, "Main edits x")

    {:ok, train} =
      Train.form(main, [a], base: "main", name: "t3", dir: Path.join(dir, "trains"))

    assert train.merged == []
    assert train.worktree == nil
    refute File.exists?(Path.join([dir, "trains", "t3"]))
    {out, 0} = System.cmd("git", ~w(branch --list train/t3), cd: main)
    assert out == ""
  end

  test "settings read land: from .gatehouse.exs with the defaults beside", %{main: main} do
    put(main, ".gatehouse.exs", "[land: [proof: :remote, settle_s: 60, max_lanes: 2]]\n")

    assert %{settle_s: 60, max_wait_s: 1200, max_lanes: 2, train_refs: ["land/", "train/"]} =
             Train.settings(main)
  end

  test "a setting that is no positive integer is refused by name" do
    assert_raise ArgumentError, ~r/land: \[max_lanes:\]/, fn ->
      Train.settings(max_lanes: 0)
    end
  end

  test "this repository's .gatehouse.exs sets the train keys" do
    root = Path.expand("../../../../..", __DIR__)
    land = Gatehouse.Config.section(:land, root)

    assert Keyword.take(land, [:settle_s, :max_wait_s, :max_lanes]) == [
             settle_s: 300,
             max_wait_s: 1200,
             max_lanes: 3
           ]

    assert %{settle_s: 300, max_wait_s: 1200, max_lanes: 3} = Train.settings(root)
  end
end
