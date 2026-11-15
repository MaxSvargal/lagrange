defmodule Lagrange.Loop.WatchStallRetryTest do
  # protects: coding-loop/FR-476 a stalled change starts again once its base
  # moved, after a cool-down, a bounded number of times; coding-loop/FR-478
  # the same stall after its retries asks a person once; coding-loop/FR-479
  # the wait line names what the stalled change waits for.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Config
  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Loop}
  alias Lagrange.Loop.Worktree

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "2.1 Second"])})}

  defp move_main!(root, file \\ "lib/fix.ex") do
    write!(root, file, "fix #{System.unique_integer([:positive])}")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move main"])
    git!(root, ["rev-parse", "HEAD"])
  end

  # A code loop of `change` that started at `commit` and stalled on `task`
  # with `finding` at base `base` (none recorded when `nil`).
  defp stalled!(root, change, opts \\ []) do
    commit = opts[:commit] || git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", commit: commit},
        action: :start
      )

    # A few git reads between the start and the stall, so the stall is later.
    for _ <- 1..3, do: git!(root, ["rev-parse", "HEAD"])
    base = Keyword.get(opts, :base, commit)

    data =
      %{
        "task" => opts[:task] || "2.1",
        "verdict" => "stalled",
        "reason" => opts[:finding] || "gate red: shard consolidation race"
      }
      |> then(&if(base, do: Map.put(&1, "base", base), else: &1))

    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, change: change, kind: "verdict", data: data},
      action: :record
    )

    Ash.update!(loop, %{outcome: :stalled}, action: :finish)
  end

  defp stall_at(loop) do
    [event] = events(loop, "verdict")
    event.inserted_at
  end

  defp after_stall(loop, minutes), do: DateTime.add(stall_at(loop), minutes * 60)

  defp branch!(root, loop, change \\ "c") do
    branch = Worktree.branch(change, String.slice(loop.id, 0, 8))
    git!(root, ["branch", branch, loop.commit])
    branch
  end

  # A commit on a side branch off main that main never takes in, touching `file`.
  defp side!(root, file) do
    side = Path.join(Path.dirname(root), "side-#{System.unique_integer([:positive])}")
    git!(root, ["worktree", "add", "-q", "--detach", side, "main"])
    write!(side, file, "side")
    git!(side, ["add", "-A"])
    git!(side, ["commit", "-q", "-m", "side"])
    git!(side, ["rev-parse", "HEAD"])
  end

  defp wait(decision, id), do: decision.waiting |> List.keyfind(id, 0) |> elem(1)

  defp short(sha), do: String.slice(sha, 0, 8)

  @tag scenario: "coding-loop/FR-476/S1"
  test "a moved base starts the stalled change again from its branch", %{dir: dir} do
    root = repo!(dir, @one)
    loop = stalled!(root, "c")
    branch = branch!(root, loop)
    move_main!(root)

    assert tick(root, now: after_stall(loop, 40)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => branch}
    refute opts[:loop].id == loop.id

    [started] = events(opts[:loop], "watch_started")
    assert started.data["retry_of"] == %{"c" => loop.id}
    assert started.data["retry"] == %{"c" => 1}
    assert started.data["retries"] == %{"c" => 2}
  end

  @tag scenario: "coding-loop/FR-476/S2"
  test "an unmoved base keeps the stalled change waiting", %{dir: dir} do
    root = repo!(dir, @one)
    a = git!(root, ["rev-parse", "HEAD"])
    loop = stalled!(root, "c")

    decision = tick(root, now: after_stall(loop, 40))
    assert decision.start == []
    refute_received {:started, _, _, _}
    assert wait(decision, "c") =~ "retries when main moves past #{short(a)}"
  end

  @tag scenario: "coding-loop/FR-476/S2"
  test "a head that left the stall's base behind with the same change tree waits",
       %{dir: dir} do
    root = repo!(dir, @one)
    x = side!(root, "lib/x.ex")
    loop = stalled!(root, "c", base: x)
    move_main!(root)

    decision = tick(root, now: after_stall(loop, 40))
    assert decision.start == []
    assert wait(decision, "c") =~ "retries when main moves past #{short(x)}"
  end

  @tag scenario: "coding-loop/FR-476/S3"
  test "a moved base inside the cool-down waits until 30 minutes after the stall",
       %{dir: dir} do
    root = repo!(dir, @one)
    loop = stalled!(root, "c")
    move_main!(root)

    decision = tick(root, now: after_stall(loop, 10))
    assert decision.start == []
    at = after_stall(loop, 30) |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    assert wait(decision, "c") =~ "retries at #{at}"
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-476/S3"
  test "the cool-down counts from the stall, not from the loop's start", %{dir: dir} do
    root = repo!(dir, @one)
    loop = stalled!(root, "c")
    move_main!(root)
    assert DateTime.compare(stall_at(loop), loop.inserted_at) == :gt

    just_before = DateTime.add(after_stall(loop, 30), -1, :microsecond)
    assert tick(root, now: just_before).start == []
    assert tick(root, now: after_stall(loop, 30)).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-476/S4"
  test "a rewritten base with a changed change directory starts again", %{dir: dir} do
    root = repo!(dir, @one)
    x = side!(root, "openspec/changes/c/notes.md")
    loop = stalled!(root, "c", base: x)
    move_main!(root)

    assert tick(root, now: after_stall(loop, 40)).start == [["c"]]
    assert_received {:started, "code", ["c"], _opts}
  end

  @tag scenario: "coding-loop/FR-476/S1"
  test "a stall records the base its branch held and the change's tree there", %{dir: dir} do
    root = repo!(dir, @one)
    test = self()

    # The first turn's branch takes in main that moved after the loop
    # started, so the base it held at the stall is not the loop's commit.
    take_in = fn request ->
      moved = move_main!(root)
      git!(request.cwd, ["merge", "-q", "--no-edit", "main"])
      send(test, {:moved, moved})
    end

    {{:ok, :stalled, loop}, _} =
      run_loop(root, ["c"], [%{run: take_in, write: %{"lib/a.ex" => "RED"}}, %{}])

    assert_received {:moved, moved}
    refute loop.commit == moved
    assert [verdict] = Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "stalled"))
    assert verdict.data["task"] == "1.1"
    assert verdict.data["base"] == moved
    assert verdict.data["tree"] == Git.tree(root, moved, "c")
    assert is_binary(verdict.data["tree"])
  end

  @tag scenario: "coding-loop/FR-476/S5"
  test "the retry settings are whole numbers of 0 or more" do
    health = Config.validate([])[:health]
    assert health[:stall_retries] == 2
    assert health[:stall_cooldown_minutes] == 30
    assert Config.validate(health: [stall_retries: 0])[:health][:stall_retries] == 0

    for key <- [:stall_retries, :stall_cooldown_minutes], value <- [-1, nil, 1.5, "2"] do
      assert_raise ArgumentError, ~r/#{key}/, fn -> Config.validate(health: [{key, value}]) end
    end
  end

  defp items(root, kind), do: Enum.filter(Inbox.items(root), &(&1.kind == kind))

  defp notices(log, kind) do
    log
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
    |> Enum.filter(&(&1["kind"] == kind))
  end

  @tag scenario: "coding-loop/FR-478/S1"
  test "the same stall after two retries asks a person once", %{dir: dir} do
    log = Path.join(dir, "on_wait.log")
    root = repo!(dir, @one, config: "[on_wait: \"cat >> #{log}; echo >> #{log}\"]")

    loops =
      for sha <- ["abc1234", "def5678", "0a1b2c3"] do
        loop = stalled!(root, "c", finding: "gate red at #{sha}: shard race\nmore")
        move_main!(root)
        loop
      end

    newest = List.last(loops)

    for _ <- 1..2 do
      decision = tick(root, now: after_stall(newest, 40))
      assert decision.start == []
      assert wait(decision, "c") =~ "its loop #{short(newest.id)} stalled 2 of 2; asks a person"
    end

    refute_received {:started, _, _, _}
    assert [%{"change" => "c"}] = notices(log, "stalled")
    assert [item] = items(root, "stalled")
    assert item.addressee == "person"
    assert item.change == "c"
    assert item.reason =~ "task 2.1 stalled 3 times"
    assert item.reason =~ "gate red at 0a1b2c3: shard race."
    refute item.reason =~ "more"
    assert item.reason =~ "mix lagrange.loop run c --from #{short(newest.id)}"
  end

  @tag scenario: "coding-loop/FR-478/S2"
  test "a stall on another task starts a new count", %{dir: dir} do
    root = repo!(dir, @one)
    stalled!(root, "c", task: "2.1")
    move_main!(root)
    loop = stalled!(root, "c", task: "3.1")
    move_main!(root)

    assert tick(root, now: after_stall(loop, 40)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    [started] = events(opts[:loop], "watch_started")
    assert started.data["retry_of"] == %{"c" => loop.id}
    assert started.data["retry"] == %{"c" => 1}
  end

  @tag scenario: "coding-loop/FR-478/S3"
  test "no retries asks at the first stall", %{dir: dir} do
    root = repo!(dir, @one, config: "[health: [stall_retries: 0]]")
    loop = stalled!(root, "c")
    move_main!(root)

    decision = tick(root, now: after_stall(loop, 40))
    assert decision.start == []
    assert wait(decision, "c") =~ "stalled 0 of 0; asks a person"
    assert [%{change: "c", addressee: "person"}] = items(root, "stalled")
  end

  @tag scenario: "coding-loop/FR-478/S4"
  test "a run by hand closes the ask", %{dir: dir} do
    root = repo!(dir, @one, config: "[health: [stall_retries: 0]]")
    loop = stalled!(root, "c")
    move_main!(root)
    tick(root, now: after_stall(loop, 40))
    assert [_item] = items(root, "stalled")

    Ash.create!(
      Loop,
      %{
        repo_root: root,
        changes: ["c"],
        base: "main",
        kind: "code",
        commit: git!(root, ["rev-parse", "HEAD"]),
        owner: System.pid()
      },
      action: :start
    )

    tick(root, now: after_stall(loop, 41))
    assert items(root, "stalled") == []
  end

  @tag scenario: "coding-loop/FR-479/S1"
  test "the wait lines name the three cases and a dependant names its blocker's case",
       %{dir: dir} do
    one = planned("status: approved\n", %{tasks: tasks(["2.1 Second"])})

    root =
      repo!(dir, %{
        "c1" => one,
        "c2" => one,
        "c3" => one,
        "d" => planned("status: approved\ndepends_on: [c1]\n", %{tasks: tasks(["1.1 First"])})
      })

    c3 = for _ <- 1..3, do: stalled!(root, "c3")
    c2 = stalled!(root, "c2")
    move_main!(root)
    head = git!(root, ["rev-parse", "HEAD"])
    c1 = stalled!(root, "c1")

    decision = tick(root, now: after_stall(c2, 10))
    assert decision.start == []

    c1_line = "its loop #{short(c1.id)} stalled; retries when main moves past #{short(head)}"
    assert wait(decision, "c1") =~ c1_line <> " (retry 1 of 2)"

    at = after_stall(c2, 30) |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    assert wait(decision, "c2") =~
             "its loop #{short(c2.id)} stalled; retries at #{at} (retry 1 of 2)"

    assert wait(decision, "c3") =~
             "its loop #{short(List.last(c3).id)} stalled 2 of 2; asks a person"

    assert wait(decision, "d") =~
             "c1, whose loop #{short(c1.id)} stalled; retries when main moves past #{short(head)} (retry 1 of 2)"
  end
end
