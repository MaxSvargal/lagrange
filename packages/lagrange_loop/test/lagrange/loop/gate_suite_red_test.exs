defmodule Lagrange.Loop.GateSuiteRedTest do
  # protects: coding-loop/FR-811, coding-loop/FR-812
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Gate, MainStatic}

  @fixtures Path.expand("../../fixtures/loop/gates", __DIR__)

  defp fixture(name), do: File.read!(Path.join(@fixtures, name))

  defp red?(dir), do: match?({:ok, "RED" <> _}, File.read(Path.join(dir, "lib/a.ex")))

  @tag scenario: "coding-loop/FR-811/S1"
  test "the fails alone line names two tests" do
    check = Gate.parse(fixture("suite_red_alone.txt"), 1)

    assert %{environment: nil, passed: false, failing: ["test"]} = check
    assert [registry, serial] = check.findings

    assert %{step: "test", file: "test/support/fixtures/registry_test.exs", line: 86} = registry
    assert registry.owner == :agent
    assert registry.message =~ "Assertion with == failed"

    assert %{step: "test", file: "test/suite/serial_reasons_test.exs", line: 20} = serial
    assert %{owner: :agent, message: "fails alone"} = serial
  end

  @tag scenario: "coding-loop/FR-811/S1"
  test "a fails alone line that names no test file is not the suite's" do
    assert %{environment: :harness, findings: []} =
             Gate.parse("fails alone: the printer in room 4:12\n", 1)
  end

  @tag scenario: "coding-loop/FR-811/S2"
  test "ExUnit failure blocks without a fails alone line" do
    out = """
      1) test a (A)
         test/a_test.exs:12
         expected a

      2) test b (B)
         test/b_test.exs:7
         expected b

    Failed: 2 tests
    """

    assert %{environment: nil, findings: [a, b]} = Gate.parse(out, 1)
    assert %{step: "test", file: "test/a_test.exs", line: 12, owner: :agent} = a
    assert a.message =~ "expected a"
    refute a.message =~ "expected b"
    assert %{step: "test", file: "test/b_test.exs", line: 7, owner: :agent} = b
  end

  @tag scenario: "coding-loop/FR-811/S3"
  test "the runner sends a named suite red to the coder", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    test = self()

    check = fn d, _gate, _base, opts ->
      if red?(d) do
        send(test, {:red_gate, opts[:route]})
        log = Path.join(@fixtures, "suite_red_alone.txt")
        Map.merge(Gate.parse(File.read!(log), 1), %{seat: "check-178", exit: 1, log: log})
      else
        check(d)
      end
    end

    {{:ok, :converged, loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "RED"}}, %{write: %{"lib/a.ex" => "fixed"}}],
        check: check
      )

    assert_received {:red_gate, nil}
    refute_received {:red_gate, _}

    assert [_repair] = events(loop, "repair")
    assert events(loop, "harness_fault") == []
    assert [%{state: :converged, ask: nil}] = runs(loop)

    [_first, repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "test/support/fixtures/registry_test.exs"
    assert repair.prompt =~ "test/suite/serial_reasons_test.exs"
  end

  @tag scenario: "coding-loop/FR-811/S3"
  test "a pin raise or a task never leaves a failing test to main" do
    for name <- ~w(suite_red_alone.txt suite_red_unclean.txt unclean_alone.txt) do
      assert MainStatic.outside(Gate.parse(fixture(name), 1).findings, ["mix.exs"]) == nil
    end
  end

  @tag scenario: "coding-loop/FR-812/S1"
  test "a suite red with an asset build in the checkout" do
    assert %{environment: nil, findings: [registry, serial, left]} =
             Gate.parse(fixture("suite_red_unclean.txt"), 1)

    assert registry.file == "test/support/fixtures/registry_test.exs"
    assert serial.file == "test/suite/serial_reasons_test.exs"
    assert %{step: "test", file: "priv/static/assets/", line: nil, owner: :agent} = left
    assert left.message =~ "build under System.tmp_dir!/0"
  end

  @tag scenario: "coding-loop/FR-812/S2"
  test "an unclean checkout alone" do
    assert %{environment: nil, passed: false, findings: [left]} =
             Gate.parse(fixture("unclean_alone.txt"), 1)

    assert %{step: "test", file: "priv/static/assets/", owner: :agent} = left
  end

  @tag scenario: "coding-loop/FR-812/S2"
  test "a link back into the checkout is a finding too" do
    out =
      "** (Mix) the lanes left the machine or checkout unclean:\n  tmp/link: links back into the checkout\n"

    assert %{environment: nil, findings: [%{file: "tmp/link"}]} = Gate.parse(out, 1)
  end
end
