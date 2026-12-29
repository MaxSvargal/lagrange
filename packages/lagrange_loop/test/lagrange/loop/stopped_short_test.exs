defmodule Lagrange.Loop.StoppedShortTest do
  # protects: a coder that stops below the soft share parks with its own
  # reason instead of a soft overflow, and an overflow with no estimate of
  # the rest parks for a choice instead of a split.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Status

  @budget "[session_tokens: 220_000, soft_share: 0.8]"

  defp partial(fields),
    do:
      Map.merge(
        %{
          "partial" => true,
          "done" => "nothing yet",
          "learned" => "nothing",
          "fragile" => "nothing",
          "next" => "write the rest"
        },
        fields
      )

  defp root!(dir, config \\ @budget),
    do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot", "1.2 Then"])}}, config: config)

  defp unset!(root),
    do: assert(Lagrange.Loop.Config.load(root)[:standing][:overflow] == :ask)

  @tag scenario: "coding-loop/FR-242/S1"
  test "a partial note far below the soft share parks with its reason", %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{
          calls: [29_000, 40_000, 47_520],
          note: partial(%{"not_done" => "waits for change x to land"})
        },
        %{
          write: %{"lib/a.ex" => "wip"},
          note: partial(%{"not_done" => "waits for change x to land"})
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [run, next] = runs(loop)
    assert run.state == :waiting
    assert run.ask == "blocked: task 1.1: waits for change x to land"
    assert [%{data: %{"peak" => 47_520, "soft" => 176_000}}, _] = events(loop, "stopped")
    assert events(loop, "overflow") == []
    [_, overflows] = String.split(Status.report(root), "Overflows:\n")
    assert String.trim(overflows) == ""
    assert next.state == :converged
  end

  @tag scenario: "coding-loop/FR-242/S2"
  test "a partial note past the soft share stays an overflow", %{dir: dir} do
    root = root!(dir)

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(%{"not_done" => "the other half", "rest_tokens" => 40_000})
        },
        %{write: %{"lib/a.ex" => "done"}},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert [%{data: %{"kind" => "soft", "outcome" => "continue"}}] = events(loop, "overflow")
    assert events(loop, "stopped") == []
  end

  @tag scenario: "coding-loop/FR-243/S1"
  test "a soft overflow without an estimate parks for a choice", %{dir: dir} do
    root = root!(dir)
    unset!(root)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(%{"not_done" => "the other half"})
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert [%{data: %{"outcome" => "choose"}}] = events(loop, "overflow")
    [run | _] = runs(loop)

    assert run.ask ==
             "overflow: choose continue, split or rewrite for task 1.1 (no estimate of the rest)"
  end

  @tag scenario: "coding-loop/FR-243/S2"
  test "an estimate that does not fit still splits", %{dir: dir} do
    root = root!(dir)
    unset!(root)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(%{"not_done" => "the other half", "rest_tokens" => 300_000})
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert [%{data: %{"outcome" => "split"}}] = events(loop, "overflow")
    [run | _] = runs(loop)
    assert run.ask =~ ~r/^overflow: split the rest of task 1\.1/
  end

  test "under standing: [overflow: :split] an overflow splits with no ask, an escalation still asks",
       %{dir: dir} do
    root =
      root!(dir, "[session_tokens: 220_000, soft_share: 0.8, standing: [overflow: :split]]")

    soft = [100_000, 180_000, 181_000]

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: soft,
          soft_note: partial(%{"not_done" => "the other half"})
        },
        %{
          run: fn request ->
            path = Path.join(request.cwd, "openspec/changes/c/tasks.md")
            body = File.read!(path)

            File.write!(
              path,
              String.replace(
                body,
                "- [ ] 1.1 Build the lot\n",
                "- [ ] 1.1 Build the lot\n  - [ ] 1.1.1 Write the other half. Verify its test. {tokens: 30000}\n"
              )
            )
          end
        },
        %{write: %{"lib/a.ex" => "done"}},
        %{
          write: %{"lib/b.ex" => "wip"},
          calls: soft,
          soft_note:
            partial(%{
              "blocked" => %{
                "kind" => "data_loss",
                "text" => "drops the users table",
                "evidence" => "lib/b.ex:1"
              }
            })
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert Enum.map(events(loop, "overflow"), & &1.data["outcome"]) == ["split", "blocked"]

    planners = for r <- ScriptedAgent.requests(script), r.prompt =~ "Role: planner", do: r
    assert length(planners) == 1

    by_task = Map.new(runs(loop), &{&1.task, &1})
    assert by_task["1.1"].state == :converged
    assert by_task["1.1.1"].state == :converged
    assert by_task["1.2"].state == :waiting

    assert by_task["1.2"].ask ==
             "blocked: task 1.2: data_loss: drops the users table (evidence: lib/b.ex:1)"
  end
end
