defmodule Lagrange.Loop.GateSeatOutputTest do
  # protects: coding-loop/FR-796, a seat run with no step line and no summary
  # line is run again here before the turn is judged, and a slot with no
  # dependencies is not a harness fault.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate

  @fixtures Path.expand("../../fixtures/loop/gates", __DIR__)

  defp fixture(name), do: File.read!(Path.join(@fixtures, name))

  defp red?(dir), do: match?({:ok, "RED" <> _}, File.read(Path.join(dir, "lib/a.ex")))

  @local ~s({"name":"precommit","status":"failed","owner":"agent","findings":[{"file":"lib/a.ex","line":1,"message":"RED marker"}]})

  @tag scenario: "coding-loop/FR-796/S1"
  test "a seat output that ends with failed tests and names no step is seat output" do
    check = Gate.parse(fixture("seat_output_failed.txt"), 1)

    assert %{environment: :seat_output, findings: [], passed: false} = check
    assert check.tail =~ "Failed: 3 tests"
  end

  @tag scenario: "coding-loop/FR-796/S1"
  test "recorded seat outputs with no result line are seat output, not harness" do
    for name <-
          ~w(seat_output_violations.txt seat_output_wall_time.txt seat_output_connections.txt) do
      assert %{environment: :seat_output, findings: []} = Gate.parse(fixture(name), 1), name
    end
  end

  @tag scenario: "coding-loop/FR-796/S1"
  test "a red with no seat line and no step is still a harness fault" do
    assert %{environment: :harness} = Gate.parse("Failed: 3 tests\n", 1)
  end

  @tag scenario: "coding-loop/FR-796/S1"
  test "the runner runs a seat output again here and resumes the coder", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    test = self()

    check = fn d, _gate, _base, opts ->
      red? = red?(d)
      send(test, {:checked, opts[:route]})

      cond do
        not red? -> check(d)
        opts[:route] == false -> Gate.parse(@local, 1)
        true -> Map.put(Gate.parse(fixture("seat_output_failed.txt"), 1), :seat, "check-178")
      end
    end

    {{:ok, :converged, loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "RED"}}, %{write: %{"lib/a.ex" => "fixed"}}],
        check: check
      )

    assert_received {:checked, nil}
    assert_received {:checked, false}
    [_first, second] = ScriptedAgent.requests(script)
    assert second.prompt =~ "lib/a.ex"
    assert second.prompt =~ "RED marker"
    assert [%{state: :converged}] = runs(loop)

    refute Enum.any?(
             events(loop, "verdict"),
             &(&1.data["environment"] in ["harness", "seat_output"])
           )
  end

  @tag scenario: "coding-loop/FR-796/S1"
  test "a second red that names no step parks as harness", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

    check = fn d, _gate, _base, opts ->
      if red?(d),
        do:
          Gate.parse(
            if(opts[:route] == false, do: "boom\n", else: fixture("seat_output_failed.txt")),
            1
          ),
        else: check(d)
    end

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "RED"}}], check: check)

    [run] = runs(loop)
    assert run.ask =~ "a harness fault (harness)"
  end

  @tag scenario: "coding-loop/FR-796/S2"
  test "a check that ends with errors on dependencies is a slot" do
    check = Gate.parse(fixture("slot_no_deps.txt"), 1)

    assert %{environment: :slot, findings: [], passed: false} = check
    assert check.tail =~ "Can't continue due to errors on dependencies"
  end
end
