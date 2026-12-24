defmodule Lagrange.Loop.GateClassTest do
  # protects: coding-loop/FR-1925 each gate_run event carries the class and
  # cause the gate's exit, steps and log give it.
  use Lagrange.Loop.Case, async: true

  @passed_on_rerun """
  {"name":"precommit","status":"failed","findings":[{"file":null,"line":null,"message":"failed on 379867.fornex.cloud, load 237.2/24"}]}
  an overload red: it reruns once and the gate goes on
  failed on 379867.fornex.cloud, load 237.2/24, 15557 s; passed on check-178, load 8.74/48, 12507 s
  """

  @timed_out """
  {"name":"tests","status":"failed","findings":[{"file":"test/a_test.exs","line":3,"message":"2 tests failed"}]}
  tests failed at load 73.3 over ceiling 24

    1) test reads the rows (ATest)
       test/a_test.exs:3
       ** (ExUnit.TimeoutError) test timed out after 60000ms. You can change the timeout:

    2) test writes the rows (BTest)
       test/b_test.exs:11
       ** (ExUnit.TimeoutError) test timed out after 60000ms. You can change the timeout:

  Finished in 900.1 seconds
  12 tests, 2 failures
  """

  defp log!(dir, name, text) do
    path = Path.join(dir, name)
    File.write!(path, text)
    path
  end

  defp finding(step, file, line, message),
    do: %{step: step, file: file, line: line, message: message, fix: nil, owner: :agent}

  # The fixture `first` the first time `lib/a.ex` is there, a green check
  # before and after it.
  defp once(first) do
    fn d, _gate, _base, _opts ->
      if File.exists?(Path.join(d, "lib/a.ex")) and Process.get(:fixture) == nil do
        Process.put(:fixture, true)
        first
      else
        check(d)
      end
    end
  end

  defp gate_run(loop, log), do: Enum.find(events(loop, "gate_run"), &(&1.data["log"] == log))

  @tag scenario: "coding-loop/FR-1925/S1"
  test "a gate that passed on its overload rerun is green", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

    first = %{
      passed: false,
      gaming: false,
      exit: 0,
      findings: [finding("precommit", nil, nil, "failed on 379867.fornex.cloud, load 237.2/24")],
      failing: ["precommit"],
      environment: nil,
      log: log!(dir, "rerun.log", @passed_on_rerun)
    }

    {_result, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{}, %{}], check: once(first))

    %{data: d} = gate_run(first_loop(root), first.log)
    assert d["outcome"] == "red_agent"
    assert d["class"] == "green"
  end

  @tag scenario: "coding-loop/FR-1925/S2"
  test "a seat the heavy-run route could not reach is not the cause of a red" do
    log = """
    route mix precommit: local host 26 s; check not answering (answered exit 255: ssh: Could not resolve hostname check: No address associated with hostname) -> local
    no seat came under its ceiling within 10 minutes for the rerun: host load 30.07 over ceiling 24, check not answering ("answered exit 255: ssh: Could not resolve hostname check: No address associated with hostname")
    failed steps:
      loop.rehearsal:
        openspec/changes/c/rehearsal.txt is missing
    """

    assert %{class: "lint", cause: "loop.rehearsal"} =
             Lagrange.Loop.GateClass.of(%{exit: 1, failing: ["loop.rehearsal"], log: log})

    assert %{class: "harness", cause: "network"} =
             Lagrange.Loop.GateClass.of(%{
               exit: 1,
               failing: ["deps.get"],
               log: log <> "ssh: Could not resolve hostname hex.pm\n"
             })
  end

  @tag scenario: "coding-loop/FR-2256/S1"
  test "a pinned commit missing on the fetch route is its own cause" do
    for line <- [
          "fatal: reference is not a tree: 39113bdf38",
          "fatal: remote error: upload-pack: not our ref 39113bdf38"
        ] do
      log =
        "* Updating lagrange\n#{line}\n** (Mix) Command \"git --git-dir=.git checkout\" failed\n"

      assert %{class: "harness", cause: "deps_fetch"} =
               Lagrange.Loop.GateClass.of(%{exit: 1, failing: [], log: log})
    end
  end

  test "a network error a passing test logged is not the cause of a failed test" do
    log = """
    [warning] webhook delivery failed: econnrefused
      1) test appends the ledger line (LedgerTest)
         test/task_ledger_test.exs:12
         Assertion with == failed
    """

    assert %{class: "defect", cause: "task_ledger_test.exs:12"} =
             Lagrange.Loop.GateClass.of(%{exit: 1, failing: ["tests"], log: log})

    assert %{class: "harness", cause: "network"} =
             Lagrange.Loop.GateClass.of(%{
               exit: 1,
               failing: ["tests"],
               log: log <> "     ** (Mint.TransportError) econnrefused\n"
             })
  end

  @tag scenario: "coding-loop/FR-1925/S2"
  test "failed tests that timed out at load are a harness red", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

    first = %{
      passed: false,
      gaming: false,
      exit: 1,
      findings: [finding("tests", "test/a_test.exs", 3, "2 tests failed")],
      failing: ["tests"],
      environment: nil,
      log: log!(dir, "timeouts.log", @timed_out)
    }

    {_result, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{}, %{}],
        check: once(first),
        waits: [load: fn -> 0 end, budget: 1, sleep: fn _ms -> :ok end]
      )

    %{data: d} = gate_run(first_loop(root), first.log)
    assert d["class"] == "harness"
    assert d["cause"] == "load-timeouts"

    assert d["tests"] == [
             %{"test" => "a_test.exs:3", "timed_out" => true},
             %{"test" => "b_test.exs:11", "timed_out" => true}
           ]
  end

  @corpus Path.expand("../../fixtures/verdict_corpus", __DIR__)
  @every_step ~w(format compile credo source_rules tests)

  @tag scenario: "coding-loop/FR-12242/S1"
  test "a build that broke before any step is a harness red with a named cause" do
    for log <- ~w(1222-dep-rebar.log 1222-lock-mismatch.log) do
      text = File.read!(Path.join(@corpus, log))

      assert %{class: "harness", cause: "cold-build"} =
               Lagrange.Loop.GateClass.of(%{exit: 1, failing: @every_step, log: text})
    end
  end

  @tag scenario: "coding-loop/FR-12242/S2"
  test "one broken dependency has one signature whatever file the compiler names first" do
    text = File.read!(Path.join(@corpus, "1222-dep-rebar.log"))

    other =
      String.replace(
        text,
        ~r/yamerl_app.erl:33:10: .*/,
        "yamerl_node.erl:31:10: can't find include file \"yamerl_errors.hrl\""
      )

    red = %{class: "harness", cause: "cold-build"}
    first = Lagrange.Loop.GateClass.first_error(red, text, [], ["mix.lock"])

    assert first["first_error"] =~ ~s(can't find include file "yamerl_nodes.hrl")
    assert first["outside"]

    assert Lagrange.Loop.GateClass.first_error(red, other, [], [])["signature"] ==
             first["signature"]

    lock = File.read!(Path.join(@corpus, "1222-lock-mismatch.log"))

    refute Lagrange.Loop.GateClass.first_error(red, lock, [], [])["signature"] ==
             first["signature"]
  end

  test "a refused seat has one signature whatever call it refused" do
    red = %{class: "harness", cause: "seat-refused"}

    sign = fn call ->
      log = "fatal: unrecognized command 'lagrange-lane-gate app mix:#{call}'\n"
      Lagrange.Loop.GateClass.first_error(red, log, [], [])["signature"]
    end

    assert sign.(String.duplicate("YzouAGg6", 9)) == sign.(String.duplicate("NWVmMGQx", 12))
  end

  @tag scenario: "coding-loop/FR-12242/S3"
  test "a lint red lies outside only when it names no file the change touched" do
    red = %{class: "lint", cause: "format"}
    findings = [%{file: nil, message: "mix format failed:\n  * lib/a.ex"}]
    outside = &Lagrange.Loop.GateClass.first_error(red, "", findings, &1)["outside"]

    refute outside.(["lib/a.ex"])
    refute outside.(["packages/p/lib/a.ex"])
    assert outside.(["lib/b.ex"])
  end

  defp first_loop(root) do
    Lagrange.Loop.Store.Loop
    |> Ash.read!()
    |> Enum.filter(&(&1.repo_root == root))
    |> Enum.sort_by(& &1.inserted_at, DateTime)
    |> hd()
  end
end
