# protects: coding-loop/FR-10456 a landed batch of converged tasks gets one review over its diff, and its blocking findings become repair runs
defmodule Lagrange.Loop.TaskLandReviewTest do
  use Lagrange.Loop.Case, async: true

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"

  defp root!(dir) do
    change =
      planned("status: approved\n", %{
        tasks:
          tasks([
            "1.1 Edit `lib/c1.ex` {tokens: 1000}",
            "1.2 Check the level by hand {person: machine}"
          ])
      })

    repo!(dir, %{"c" => change}, config: @config)
  end

  @finding %{
    "file" => "lib/c1.ex",
    "line" => 1,
    "message" => "the level is dropped",
    "fix" => "keep the level",
    "blocking" => true
  }

  @tag scenario: "coding-loop/FR-10456/S1"
  test "a landed batch is reviewed over its diff and a blocking finding runs a repair",
       %{dir: dir} do
    root = root!(dir)
    review = ScriptedAgent.start([verdict("block", [@finding])])

    {{:ok, _outcome, loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/c1.ex" => "ok 1"}}, %{write: %{"lib/c1.ex" => "kept"}}],
        review: review
      )

    assert [%{data: %{"merge" => merge}}] = events(loop, "task_landed")
    assert [batch] = events(loop, "batch_reviewed")
    assert batch.data["merge"] == merge
    assert batch.data["verdict"] == "block"
    assert batch.data["blocking"] == 1

    [request] = ScriptedAgent.requests(review)
    assert request.prompt =~ "lib/c1.ex"
    refute request.prompt =~ "lib/app.ex"

    assert [%{data: %{"task" => "finish-batch-1.1", "outcome" => "converged"}}] =
             events(loop, "batch_repair")

    [_task, repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "lib/c1.ex:1 the level is dropped (fix: keep the level)"
  end

  test "a passing batch review runs nothing more", %{dir: dir} do
    {{:ok, _outcome, loop}, script} =
      run_loop(root!(dir), ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}], review: [verdict("pass")])

    assert [%{data: %{"verdict" => "pass", "blocking" => 0}}] = events(loop, "batch_reviewed")
    assert events(loop, "batch_repair") == []
    assert length(ScriptedAgent.requests(script)) == 1
  end
end
