defmodule Lagrange.Loop.GateUnnamedRedTest do
  # protects: coding-loop/FR-525, a red the JSON lines do not name is read
  # from the summary line, a compile failure or, failing both, is a harness
  # fault the runner parks on instead of a finding sent to a coder.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate

  @fixtures Path.expand("../../fixtures/loop/gates", __DIR__)

  defp fixture(name), do: File.read!(Path.join(@fixtures, name))

  @tag scenario: "coding-loop/FR-525/S1"
  test "the summary line names the step the memory hold turned red" do
    check = Gate.parse(fixture("registries_held.txt"), 1)

    assert %{environment: nil, passed: false, failing: ["registries"]} = check
    assert [%{step: "registries", message: message, owner: :agent}] = check.findings
    assert message =~ "197 MB"
    refute Enum.any?(check.findings, &(&1.step == "gate"))
  end

  @tag scenario: "coding-loop/FR-525/S2"
  test "each step the summary names is a finding with its own message" do
    check = Gate.parse(fixture("two_steps.txt"), 1)

    assert [credo, dialyzer] = check.findings
    assert %{step: "credo", message: "the credo run crashed reading its config"} = credo
    assert %{step: "dialyzer", message: "dialyzer failed"} = dialyzer
    assert check.failing == ["credo", "dialyzer"]
  end

  @tag scenario: "coding-loop/FR-525/S3"
  test "a compile failure before any step is a compile finding" do
    check = Gate.parse(fixture("compile_error.txt"), 1)

    assert %{environment: nil, findings: [%{step: "compile", message: message}]} = check
    assert message =~ "lib/a.ex"
  end

  @tag scenario: "coding-loop/FR-525/S4"
  test "anything else is a harness fault with no finding" do
    check = Gate.parse(fixture("mix_start.txt"), 1)

    assert %{environment: :harness, findings: [], passed: false} = check
    assert check.tail =~ "** (Mix) Could not start application gatehouse"
  end

  @tag scenario: "coding-loop/FR-525/S4"
  test "a JSON line the memory hold printed again wins over the step's first line" do
    out =
      ~s({"name":"registries","status":"ok","findings":[],"fix":"edit x"}\n) <>
        ~s({"name":"registries","status":"failed","owner":"person","findings":[{"message":"registries peaked at 197 MB"}],"fix":"a person runs `mix gatehouse.memory --write`"}\n)

    assert %{findings: [%{step: "registries", owner: :person}], failing: ["registries"]} =
             Gate.parse(out, 1)
  end

  @tag scenario: "coding-loop/FR-525/S4"
  test "the runner parks a harness fault after a turn, naming the log and the line", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = Path.join(dir, "gate.sh")

    File.write!(gate, """
    #!/bin/sh
    if grep -rq BROKEN lib 2>/dev/null; then
      echo '** (Mix) Could not start application gatehouse'
      exit 1
    fi
    echo '{"name":"format","status":"ok","findings":[]}'
    """)

    File.chmod!(gate, 0o755)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "BROKEN"}}],
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate]]) end
      )

    assert length(ScriptedAgent.requests(script)) == 1
    assert events(loop, "repair") == []
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "harness"
    log = List.last(events(loop, "gate_run")).data["log"]
    assert is_binary(log)
    assert run.ask =~ log
    assert run.ask =~ "** (Mix) Could not start application gatehouse"
  end

  @tag scenario: "coding-loop/FR-525/S4"
  test "no check in the loop's code carries the finding 'named no finding'" do
    lib = Path.expand("../../../lib", __DIR__)

    hits =
      for path <- Path.wildcard(Path.join(lib, "**/*.ex")),
          File.read!(path) =~ "named no finding",
          do: Path.relative_to(path, lib)

    assert hits == []
  end
end
