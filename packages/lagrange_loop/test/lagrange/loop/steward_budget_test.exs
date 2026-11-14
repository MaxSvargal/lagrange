defmodule Lagrange.Loop.StewardBudgetTest do
  # protects: coding-loop/FR-367 the steward stops at its daily caps until
  # 00:00 UTC, ends an action past its timeout as failed, stops a trigger it
  # tried three times with no new row, and reads `pause --steward` before
  # every action, not only at the start of a pass.
  # The kill switch runs the mix task in the fixture repository.
  use Lagrange.Loop.Case, async: false

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.{PriorityHold, Steward, VerdictReact}
  alias Lagrange.Loop.Steward.{Audit, Digest, Pause}

  @now ~U[2026-11-14 10:00:00Z]
  @answer [
    id: "answer-overflow",
    action: :answer,
    repo: "product",
    trigger: [row: "ask"],
    limits: [answer: "continue"]
  ]
  @rerun [id: "rerun-red", action: :rerun, repo: "product", trigger: [row: "classified"]]

  setup %{dir: dir}, do: {:ok, steward_setup(dir)}

  defp loop!(root, args),
    do:
      File.cd!(root, fn ->
        ExUnit.CaptureIO.capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      end)

  defp ask!(ctx, id), do: row!(ctx, %{"row" => "ask", "id" => id, "run" => "run-" <> id})

  defp spent!(ctx, date, turns) do
    VerdictReact.save!(ctx.state, %{"spend" => %{date => %{"turns" => turns, "tokens" => 0}}})
  end

  @tag scenario: "coding-loop/FR-367/S1"
  test "at a cap of 40 turns with 40 spent today a new ask gets no action until 00:00 UTC",
       ctx do
    policy!(ctx, [@answer], turns_per_day: 40)
    spent!(ctx, "2026-11-14", 40)
    ask!(ctx, "ask:1")

    assert [{"cap", {:escalated, text}}] = pass(ctx, now: @now)
    refute_received {:steward, {:answer, _}, _}
    assert text =~ "40 turns" and text =~ "until 00:00 UTC"
    assert Audit.rows(ctx.log) == []

    # Escalated once a day, not once a pass.
    pass(ctx, now: DateTime.add(@now, 3600))
    assert [%{"kind" => "budget"}] = Digest.entries(ctx.root, @now)

    # The next UTC day starts with nothing spent.
    assert [{_, "answer done"}] = pass(ctx, now: ~U[2026-11-15 00:00:01Z])
    assert_received {:steward, {:answer, "continue"}, "ask:1"}
  end

  test "the turns an action reports count toward the day's cap", ctx do
    policy!(ctx, [@answer], turns_per_day: 40)
    ask!(ctx, "ask:1")
    ask!(ctx, "ask:2")
    used = {:ok, %{command: "fake answer", result: "answered", usage: %{turns: 40, tokens: 9}}}

    assert [{_, "answered"}, {"cap", {:escalated, _}}] =
             pass(ctx, now: @now, replies: [answer: used])

    assert Steward.state(ctx.state)["spend"]["2026-11-14"] == %{"turns" => 40, "tokens" => 9}
  end

  @tag scenario: "coding-loop/FR-367/S2"
  test "a pause placed after the pass began stops both queued actions, and status names who",
       ctx do
    policy!(ctx, [@answer])
    ask!(ctx, "ask:1")
    ask!(ctx, "ask:2")

    pause = fn -> loop!(ctx.root, ["pause", "--steward", "--reason", "looking at the loop"]) end

    assert [{"paused", text}] = pass(ctx, now: @now, on_queue: pause)
    refute_received {:steward, _, _}
    assert text =~ "person"
    assert Audit.rows(ctx.log) == []

    assert Enum.any?(PriorityHold.lines(ctx.root), &(&1 =~ "steward: set by person"))
    assert Pause.held(ctx.root) =~ "resume --steward"

    assert loop!(ctx.root, ["resume", "--steward"]) =~ "lifted 1 steward hold"
    assert [{_, "answer done"}, {_, "answer done"}] = pass(ctx, now: @now)
  end

  test "a steward paused before the pass reads no row", ctx do
    policy!(ctx, [@answer])
    ask!(ctx, "ask:1")
    Pause.pause(ctx.root, "orchestrator", "shadow week")

    assert [{"paused", _}] = pass(ctx, now: @now, on_queue: fn -> flunk("rows were read") end)
    refute_received {:steward, _, _}
  end

  @tag scenario: "coding-loop/FR-367/S3"
  test "a fourth rerun of the same failed step with no new row is stopped and escalated",
       ctx do
    policy!(ctx, [@rerun])
    commit = String.duplicate("c", 40)
    id = row!(ctx, %{"row" => "classified", "id" => "classified:c:r1", "commit" => commit})
    full = [rerun: {:error, "the heavy-run queue is full"}]

    for _ <- 1..3 do
      assert [{_, {:error, _}}] = pass(ctx, now: @now, replies: full)
      assert_received {:steward, :rerun, ^id}
    end

    # Control: a red step of another commit is still rerun on the same pass.
    other =
      row!(ctx, %{
        "row" => "classified",
        "id" => "classified:d:r1",
        "commit" => String.duplicate("d", 40)
      })

    assert [{"rerun-red|" <> ^id, {:escalated, text}}, {"rerun-red|" <> ^other, "rerun done"}] =
             pass(ctx, now: @now, replies: [rerun: &rerun_of(&1, id)])

    refute_received {:steward, :rerun, ^id}
    assert_received {:steward, :rerun, ^other}
    assert text =~ "three times"

    assert [%{"kind" => "thrash", "trigger" => ^id}] = Digest.entries(ctx.root, @now)
  end

  test "a new row of the same commit between tries lets the next try run", ctx do
    policy!(ctx, [@rerun])
    commit = String.duplicate("c", 40)
    id = row!(ctx, %{"row" => "classified", "id" => "classified:c:r1", "commit" => commit})
    full = [rerun: {:error, "the heavy-run queue is full"}]

    for _ <- 1..3, do: pass(ctx, now: @now, replies: full)
    row!(ctx, %{"row" => "started", "id" => "started:c:r2", "commit" => commit})

    assert [{_, {:error, _}}] = pass(ctx, now: @now, replies: full)
    assert_received {:steward, :rerun, ^id}
  end

  test "an action past the policy's timeout is ended and recorded as failed", ctx do
    policy!(ctx, [@answer], action_timeout_seconds: 0.2)
    ask!(ctx, "ask:1")
    hang = fn _ -> receive do: (:never -> :ok) end

    assert [{_, {:error, reason}}] = pass(ctx, now: @now, replies: [answer: hang])
    assert reason =~ "timed out after 200 ms"
    assert [_start, result] = Audit.rows(ctx.log)
    assert result["what"] =~ "failed: timed out"
  end

  defp rerun_of(trigger, stopped) do
    if trigger["id"] == stopped,
      do: {:error, "taken a fourth time"},
      else: {:ok, %{command: "fake rerun", result: "rerun done"}}
  end
end
