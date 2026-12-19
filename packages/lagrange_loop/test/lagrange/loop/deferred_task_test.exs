# protects: coding-loop/FR-2635 the loop never starts a deferred task or change, and a deferred task does not hold its change; coding-loop/FR-2636 an unreachable public source is not a missing machine
defmodule Lagrange.Loop.DeferredTaskTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, Watch}

  @tag scenario: "coding-loop/FR-2635/S1"
  test "coding-loop/FR-2635/S1 a later task is passed over and the change finishes", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two {later: v3}", "1.3 Three"])}})

    {{:ok, _outcome, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/c.ex" => "c"}}
      ])

    assert Enum.map(runs(loop), & &1.task) == ["1.1", "1.3"]
    assert events(loop, "skipped") == []
    assert events(loop, "finish_gate") != []
  end

  @tag scenario: "coding-loop/FR-2635/S2"
  test "coding-loop/FR-2635/S2 a deferred change is not started nor planned", %{dir: dir} do
    root =
      repo!(dir, %{
        "a" => planned("status: approved\ndeferred: v3\n"),
        "b" => planned("status: approved\ndepends_on: [a]\n")
      })

    view =
      Watch.view(root, git!(root, ["rev-parse", "HEAD"]), worktrees: Path.join(dir, "worktrees"))

    rows = Watch.read(view, Gatehouse.OpenSpec.settings(view))

    decision =
      Watch.decide(rows, %{
        paused: nil,
        limit: nil,
        live: [],
        plan_approval: :auto,
        line_tasks: 0,
        followups: MapSet.new(),
        followups_max: 10,
        ran: MapSet.new(),
        planning: MapSet.new()
      })

    assert decision.start == []
    assert decision.plan == []
    assert {"b", reason} = List.keyfind(decision.waiting, "b", 0)
    assert reason =~ "a, which is deferred until v3"
    refute List.keymember?(decision.waiting, "a", 0)
  end

  defp note(kind, on, evidence),
    do: Blocked.read(%{"blocked" => %{"kind" => kind, "on" => on, "evidence" => evidence}})

  @tag scenario: "coding-loop/FR-2636/S1"
  test "coding-loop/FR-2636/S1 a public source behind a TLS failure is sent back", %{dir: dir} do
    b =
      note(
        "missing_machine",
        "EIS (zakupki.gov.ru)",
        "curl -sS https://zakupki.gov.ru/epz/order: curl: (35) SSL_connect: SSL_ERROR_SYSCALL in connection to zakupki.gov.ru:443"
      )

    assert {:resume, line} = Blocked.check(b, dir, "c")
    assert line =~ "fixtures"
    assert line =~ "{later: TARGET live check zakupki.gov.ru}"
  end

  @tag scenario: "coding-loop/FR-2636/S2"
  test "coding-loop/FR-2636/S2 a private machine goes to the runner's gate, never to a person",
       %{dir: dir} do
    for {on, evidence} <- [
          {"the build host", "ssh: connect to host 10.0.0.5 port 22: Connection refused"},
          {"the radio dongle", "lsusb: no device 0bda:2838"},
          {"the check host", "mix lagrange.focus test/a_test.exs: connection refused"}
        ] do
      assert Blocked.check(note("missing_machine", on, evidence), dir, "c") == :gate, evidence
    end

    b = note("needs_person", "the vendor key", "curl: (6) Could not resolve host: api.vendor.com")

    assert {:decide, "decide with the best practice and record it" <> _} =
             Blocked.check(b, dir, "c")
  end
end
