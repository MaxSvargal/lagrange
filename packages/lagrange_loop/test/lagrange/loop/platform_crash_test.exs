defmodule Lagrange.Loop.PlatformCrashTest do
  # protects: coding-loop/FR-324 a crash records its class, platform when
  # the platform's own code ended the run and change otherwise.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Crashes
  alias Lagrange.Loop.Store.Loop
  alias Lagrange.Loop.Watch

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
    assert reason =~ "the watch does not start it again"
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
end
