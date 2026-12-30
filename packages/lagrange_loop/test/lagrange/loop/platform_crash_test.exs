defmodule Lagrange.Loop.PlatformCrashTest do
  # protects: coding-loop/FR-324 a crash records its class, platform when
  # the platform's own code ended the run and change otherwise;
  # coding-loop/FR-325 a platform crash starts again on new code or after a
  # doubling backoff; coding-loop/FR-326 past the limit it asks a person
  # once and status shows the class; coding-loop/FR-2260 past the limit new
  # code starts it once more.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Crashes
  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Status
  alias Lagrange.Loop.Store.Loop
  alias Lagrange.Loop.Watch
  alias Lagrange.Loop.Worktree

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "1.2 Second"])})}

  # Starts the change through a tick and runs its loop with `runner`, as
  # the loop's unit does, under code identity `identity`.
  defp crash!(root, runner, identity \\ "A") do
    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    loop = opts[:loop]
    Watch.run_started(root, loop.id, runner: runner, identity: identity)
    loop
  end

  defp crashed(loop), do: hd(events(loop, "crashed"))

  @tag scenario: "coding-loop/FR-324/S1"
  test "an undefined loop function is a platform crash", %{dir: dir} do
    root = repo!(dir, @one)

    loop =
      crash!(root, fn _, _, _, _ ->
        reraise %UndefinedFunctionError{
                  module: Lagrange.Loop.Git,
                  function: :start_point,
                  arity: 3
                },
                [{Lagrange.Loop.Git, :start_point, 3, []}, {Lagrange.Loop.Runner, :run, 3, []}]
      end)

    event = crashed(loop)
    assert event.data["class"] == "platform"
    assert event.data["identity"] == "A"
    assert event.data["error"] =~ "start_point/3"
    assert Ash.get!(Loop, loop.id).outcome == :failed
  end

  @tag scenario: "coding-loop/FR-324/S2"
  test "any other exception is a crash on merits", %{dir: dir} do
    root = repo!(dir, @one)
    loop = crash!(root, fn _, _, _, _ -> raise "boom" end)

    assert crashed(loop).data["class"] == "change"
    assert Ash.get!(Loop, loop.id).outcome == :failed

    decision = tick(root)
    assert decision.start == []
    assert [{"c", reason}] = decision.waiting
    # coding-loop/FR-665: a crash on merits is a failure the watch retries
    # later, a bounded number of times; this tick starts nothing.
    assert reason =~ "ended failed at"
    assert reason =~ "retries when main moves past"
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-324/S3"
  test "a missing key in a loop module is a platform crash", %{dir: dir} do
    root = repo!(dir, @one)

    loop =
      crash!(root, fn _, _, _, _ ->
        reraise %KeyError{key: :proofs, term: %{}},
                [{Lagrange.Loop.Preflight, :shared, 2, []}, {Lagrange.Loop.Runner, :run, 3, []}]
      end)

    assert crashed(loop).data["class"] == "platform"
  end

  @tag scenario: "coding-loop/FR-324/S3"
  test "the platform list reaches only Lagrange frames and the host's kills" do
    frame = [{Lagrange.Loop.Preflight, :shared, 2, []}]
    test_frame = [{__MODULE__, :run, 0, []}]

    assert Crashes.class(:error, %FunctionClauseError{}, frame) == "platform"
    assert Crashes.class(:error, %BadFunctionError{term: 1}, frame) == "platform"
    assert Crashes.class(:error, %KeyError{key: :k}, test_frame) == "change"
    assert Crashes.class(:error, %ArgumentError{}, frame) == "change"
    assert Crashes.class(:exit, :killed, []) == "platform"
    assert Crashes.class(:exit, :normal, []) == "change"
    assert Crashes.unit_class("oom-kill") == "platform"
    assert Crashes.unit_class("signal") == "platform"
    assert Crashes.unit_class("exit-code") == nil
  end

  @tag scenario: "coding-loop/FR-324/S4"
  test "a full disk is a platform crash", %{dir: dir} do
    root = repo!(dir, @one)

    file =
      crash!(root, fn _, _, _, _ ->
        raise File.Error, reason: :enospc, action: "write to file", path: "lib/a.ex"
      end)

    assert crashed(file).data["class"] == "platform"
    assert Ash.get!(Loop, file.id).outcome == :failed

    git =
      crash!(root, fn _, _, _, _ ->
        raise "git commit failed: fatal: write error: No space left on device"
      end)

    assert crashed(git).data["class"] == "platform"

    assert Crashes.class(:exit, :enospc, []) == "platform"
    assert Crashes.class(:exit, {:enospc, :write}, []) == "platform"
    assert Crashes.class(:exit, "no SPACE left on device", []) == "platform"
    assert Crashes.class(:exit, {:shutdown, 75}, []) == "platform"
    assert Crashes.class(:exit, {:shutdown, 1}, []) == "change"
    assert Crashes.class(:error, %RuntimeError{message: "space left: plenty"}, []) == "change"
  end

  @tag scenario: "coding-loop/FR-324/S3"
  test "a host fault wrapped in another error, a cancelled query, a busy gate host or a vanished tree is a platform crash",
       %{dir: dir} do
    wrapped =
      Ash.Error.Unknown.exception(
        errors: [
          Ash.Error.Unknown.UnknownError.exception(
            error:
              "** (UndefinedFunctionError) function Lagrange.Loop.Sessions.turn/4 is undefined " <>
                "(module Lagrange.Loop.Sessions is not available)"
          )
        ]
      )

    assert Crashes.class(:error, wrapped, [{Ash.Changeset, :run, 1, []}]) == "platform"

    stale =
      RuntimeError.exception(
        "* ** (UndefinedFunctionError) function Lagrange.Loop.Causes.cause_shape/1 is undefined or private"
      )

    assert Crashes.class(:error, stale, []) == "platform"

    canceled =
      RuntimeError.exception(
        "** (Postgrex.Error) ERROR 57014 (query_canceled) canceling statement due to statement timeout"
      )

    assert Crashes.class(:error, canceled, []) == "platform"

    busy = %MatchError{
      term:
        {:error,
         {1, "lagrange-lane-gate: 1 idle cores of 64, below the floor of 16 (load 62.71)"}}
    }

    assert Crashes.class(:error, busy, []) == "platform"

    gone = Path.join([dir, "slots", "pool-1", "1", "test", "a_test.exs"])
    vanished = File.Error.exception(reason: :enoent, action: "read file", path: gone)
    assert Crashes.class(:error, vanished, []) == "platform"

    here = Path.join(dir, "missing_test.exs")
    missing = File.Error.exception(reason: :enoent, action: "read file", path: here)
    assert Crashes.class(:error, missing, []) == "change"
  end

  @tag scenario: "coding-loop/FR-324/S3"
  test "a loop unit that ended on a build or a busy host the platform owns is a platform end" do
    assert Crashes.unit_class("success", "tar: Error\nlagrange-mix: the seat sent no build\n") ==
             "platform"

    assert Crashes.unit_class(
             "exit-code",
             "** (Mix) Can't continue due to errors on dependencies\n"
           ) == "platform"

    assert Crashes.unit_class(
             nil,
             "lagrange-lane-gate: 0 idle cores of 64, below the floor of 16 (load 64.02)\n"
           ) == "platform"

    assert Crashes.unit_class("exit-code", "run abc: failed\n") == nil
  end

  @tag scenario: "coding-loop/FR-12291/S1"
  test "a collected unit that memory pressure ended is a platform end" do
    tail = "lagrange-loop-abc.service: Failed with result 'oom-kill'.\n"
    assert Crashes.unit_class("success", tail) == "platform"

    assert Crashes.unit_class(nil, "Failed with result 'signal'.") == "platform"
    assert Crashes.unit_class(nil, "Failed with result 'exit-code'.") == nil
  end

  defp boom(_, _, _, _) do
    reraise %KeyError{key: :proofs, term: %{}}, [{Lagrange.Loop.Preflight, :shared, 2, []}]
  end

  defp branch!(root, loop) do
    branch = Worktree.branch("c", String.slice(loop.id, 0, 8))
    wt = Path.join(Path.dirname(root), "old-" <> String.slice(loop.id, 0, 8))
    git!(root, ["worktree", "add", "-q", "-b", branch, wt, "main"])
    path = "openspec/changes/c/tasks.md"

    File.write!(
      Path.join(wt, path),
      String.replace(File.read!(Path.join(wt, path)), "- [ ] 1.1", "- [x] 1.1")
    )

    write!(wt, "lib/a.ex", "a")
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "c 1.1: First"])
    branch
  end

  defp later(loop, minutes),
    do: DateTime.add(crashed(loop).inserted_at, minutes * 60)

  @tag scenario: "coding-loop/FR-325/S1"
  test "changed code starts a platform crash again from its branch", %{dir: dir} do
    root = repo!(dir, @one)
    loop = crash!(root, &boom/4, "A")
    branch = branch!(root, loop)

    assert tick(root, identity: "A", now: later(loop, 1)).start == []
    refute_received {:started, _, _, _}

    assert tick(root, identity: "B", now: later(loop, 1)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => branch}
    refute opts[:loop].id == loop.id
  end

  @tag scenario: "coding-loop/FR-325/S2"
  test "the same code waits for the backoff, then starts", %{dir: dir} do
    root = repo!(dir, @one)
    loop = crash!(root, &boom/4, "A")
    run = String.slice(loop.id, 0, 8)

    decision = tick(root, identity: "A", now: later(loop, 3))
    assert decision.start == []
    assert [{"c", reason}] = decision.waiting
    assert reason =~ "its loop #{run} ended in a platform crash at "
    next = later(loop, 10) |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    assert reason =~ "the watch starts it again at #{next}"
    refute_received {:started, _, _, _}

    assert tick(root, identity: "A", now: later(loop, 11)).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-325/S2"
  test "the backoff doubles for each earlier platform crash", %{dir: dir} do
    root = repo!(dir, @one)
    first = crash!(root, &boom/4, "A")
    assert tick(root, identity: "A", now: later(first, 11)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    second = opts[:loop]
    Watch.run_started(root, second.id, runner: &boom/4, identity: "A")

    assert tick(root, identity: "A", now: later(second, 11)).start == []
    assert tick(root, identity: "A", now: later(second, 21)).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-325/S2"
  test "a dependant names the platform crash it waits on", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])}),
        "d" => planned("status: approved\ndepends_on: [c]\n", %{tasks: tasks(["1.1 First"])})
      })

    loop = crash!(root, &boom/4, "A")
    decision = tick(root, identity: "A", now: later(loop, 3))
    assert {"d", reason} = List.keyfind(decision.waiting, "d", 0)
    assert reason =~ "c, whose loop #{String.slice(loop.id, 0, 8)} ended in a platform crash"
  end

  @tag scenario: "coding-loop/FR-326/S1"
  test "the third platform crash asks a person once and status shows the class", %{dir: dir} do
    log = Path.join(dir, "on_wait.log")
    root = repo!(dir, @one, config: "[on_wait: \"cat >> #{log}; echo >> #{log}\"]")
    loops = for _ <- 1..3, do: crash!(root, &boom/4, "A")
    run = String.slice(List.last(loops).id, 0, 8)

    assert tick(root, identity: "A").start == []
    assert tick(root, identity: "A").start == []
    refute_received {:started, _, _, _}

    notices =
      log |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

    assert [%{"change" => "c"}] = Enum.filter(notices, &(&1["kind"] == "crashed"))

    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "crashed"))
    assert item.addressee == "person"
    assert item.change == "c"
    assert item.reason =~ "its last 3 loops ended in a platform crash"
    assert item.reason =~ "KeyError"
    assert item.reason =~ "mix lagrange.loop run c --from #{run}"

    text = Status.report(root)

    for loop <- loops,
        do: assert(text =~ "loop #{String.slice(loop.id, 0, 8)} c: failed (platform crash)")
  end

  @tag scenario: "coding-loop/FR-2260/S1"
  test "past the limit, new code starts the change once and a crash on it keeps the breaker",
       %{dir: dir} do
    root = repo!(dir, @one)
    for _ <- 1..3, do: crash!(root, &boom/4, "A")

    assert tick(root, identity: "A").start == []
    assert [_] = Enum.filter(Inbox.items(root), &(&1.kind == "crashed"))

    assert tick(root, identity: "B").start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert [] = Enum.filter(Inbox.items(root), &(&1.kind == "crashed"))

    Watch.run_started(root, opts[:loop].id, runner: &boom/4, identity: "B")

    assert tick(root, identity: "B").start == []
    refute_received {:started, _, _, _}
    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "crashed"))
    assert item.reason =~ "its last 4 loops ended in a platform crash"
  end
end
