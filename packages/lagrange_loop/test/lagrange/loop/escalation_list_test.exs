defmodule Lagrange.Loop.EscalationListTest do
  # protects: coding-loop/FR-10017 a coder's blocked note is admitted only for the
  # escalation list; any other kind goes back to decide, and is gated the second time.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, Inbox}

  defp note(blocked),
    do: %{"done" => "nothing", "fragile" => "nothing", "next" => "wait", "blocked" => blocked}

  @table [
    {"data_loss", :admitted},
    {"money", :admitted},
    {"security", :admitted},
    {"tenant_isolation", :admitted},
    {"irreversible", :admitted},
    {"spec_contradiction", :admitted},
    {"product_question", :admitted},
    {"needs_person", :refused},
    {"whatever", :refused},
    {:string, :refused},
    {"missing_machine", :gated}
  ]

  defp result(:route), do: :admitted
  defp result({:decide, "decide with the best practice and record it" <> _}), do: :refused
  defp result(:gate), do: :gated
  defp result(other), do: other

  @tag scenario: "coding-loop/FR-10017/S1"
  test "block kinds admitted or refused", %{dir: dir} do
    for {kind, want} <- @table do
      blocked =
        if kind == :string,
          do: "waits on the vendor",
          else: %{"kind" => kind, "text" => "t", "evidence" => "file x.ex:1"}

      assert {kind, result(Blocked.check(Blocked.read(note(blocked)), dir, "c"))} == {kind, want}
    end

    assert Enum.sort(Blocked.kinds()) ==
             Enum.sort(
               ["waits_on_task", "waits_on_change"] ++ for({k, :admitted} <- @table, do: k)
             )
  end

  @tag scenario: "coding-loop/FR-10017/S2"
  test "a refused note twice is gated, not asked", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    person = note(%{"kind" => "needs_person", "text" => "approve it", "evidence" => "a.ex:1"})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{note: person},
        %{write: %{"lib/a.ex" => "a"}, note: person}
      ])

    [first, second] = ScriptedAgent.requests(script)
    assert second.resume == first.session
    assert second.prompt =~ "decide with the best practice and record it"
    assert [%{state: :converged, ask: nil}] = runs(loop)
    assert [%{data: %{"blocked_kind" => "needs_person"}}] = events(loop, "block_refused")
    assert Inbox.entries(root, []) == []
  end

  @tag scenario: "coding-loop/FR-10017/S3"
  test "an admitted escalation parks with its kind", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    question =
      note(%{
        "kind" => "product_question",
        "text" => "keep or delete an expired invite",
        "evidence" => "design.md:12"
      })

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], [%{note: question}])

    assert [_] = ScriptedAgent.requests(script)

    assert [
             %{
               ask:
                 "blocked: task 1.1: product_question: keep or delete an expired invite (evidence: design.md:12)"
             }
           ] =
             runs(loop)

    assert events(loop, "block_refused") == []
  end
end
