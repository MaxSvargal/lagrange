defmodule Lagrange.Loop.StewardOneActionTest do
  # protects: coding-loop/FR-1881 a trigger goes to the first entry whose
  # action holds for it, and later entries skip it; coding-loop/FR-1882 a
  # decide refused as already decided is a skip, not a failure;
  # coding-loop/FR-1883 a shadow run that cannot write the decision log says
  # so once and goes on.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Steward.Digest

  @now ~U[2026-11-29 02:00:00Z]
  @merge [
    id: "answer-base-conflict",
    action: :answer,
    repo: "product",
    trigger: [row: "ask"],
    limits: [answer: "merge main"]
  ]
  @close [
    id: "answer-no-answer",
    action: :answer,
    repo: "product",
    trigger: [row: "ask"],
    limits: [answer: "close"]
  ]
  @rerun [id: "rerun-ask", action: :rerun, repo: "product", trigger: [row: "ask"]]
  @decided "already decided by steward at 2026-11-29 01:55:00Z: merge main"

  defp ask!(ctx, id),
    do: row!(ctx, %{"row" => "ask", "id" => id, "run" => "run-" <> id})

  defp received(verb) do
    receive do
      {:steward, ^verb, id} -> [id | received(verb)]
    after
      0 -> []
    end
  end

  defp records(results), do: for({_key, {:shadow, record}} <- results, do: record)

  setup %{dir: dir}, do: {:ok, steward_setup(dir)}

  describe "one action per trigger" do
    @tag scenario: "coding-loop/FR-1881/S1"
    test "the first entry that acts takes the trigger, the second never runs", ctx do
      policy!(ctx, [@merge, @close])
      ask = ask!(ctx, "ask:a1")

      assert [{"answer-base-conflict|ask:a1", "answer done"}] = pass(ctx, now: @now)
      assert [] = pass(ctx, now: DateTime.add(@now, 300))

      assert received({:answer, "merge main"}) == [ask]
      assert received({:answer, "close"}) == []

      rows = log_rows(ctx.log)
      assert [_start, _result] = rows
      refute Enum.any?(rows, &(&1["why"] =~ "answer-no-answer"))
      refute Enum.any?(rows, &(&1["what"] =~ "failed"))

      assert [_, skip] =
               records(
                 pass(ctx, shadow: true, now: @now, carry: Lagrange.Loop.Steward.state(ctx.state))
               )

      assert skip.entry == "answer-no-answer"
      assert skip.kind == :skip
      assert skip.why == "taken by answer-base-conflict"
    end

    @tag scenario: "coding-loop/FR-1881/S2"
    test "an entry whose action does not hold leaves the trigger to the next", ctx do
      policy!(ctx, [@rerun, @close])
      ask = ask!(ctx, "ask:a1")

      assert [{"rerun-ask|ask:a1", {:escalated, _}}, {"answer-no-answer|ask:a1", "answer done"}] =
               pass(ctx, now: @now)

      assert received(:rerun) == []
      assert received({:answer, "close"}) == [ask]
    end
  end

  describe "an already decided ask" do
    @tag scenario: "coding-loop/FR-1882/S1"
    test "is a skip, never a failure, and starts no backoff", ctx do
      policy!(ctx, [@merge])
      asks = for n <- 1..4, do: ask!(ctx, "ask:a#{n}")
      replies = [replies: [answer: {:error, @decided}]]

      results = pass(ctx, [now: @now] ++ replies)
      assert Enum.map(results, &elem(&1, 1)) == List.duplicate("skipped: " <> @decided, 4)
      assert received({:answer, "merge main"}) == asks

      state = Lagrange.Loop.Steward.state(ctx.state)
      assert state["failing"] in [nil, %{}]
      assert state["tries"] == %{}

      assert [] = pass(ctx, [now: DateTime.add(@now, 300)] ++ replies)
      assert received({:answer, "merge main"}) == []

      results = for row <- log_rows(ctx.log), row["what"] =~ "result", do: row["what"]
      assert length(results) == 4
      assert Enum.all?(results, &(&1 =~ "skipped: already decided"))
      refute Enum.any?(Digest.entries(ctx.root, @now), &(&1["kind"] in ["backoff", "thrash"]))
    end
  end

  describe "a shadow run with an unwritable decision log" do
    @tag scenario: "coding-loop/FR-1883/S1"
    test "says so once, writes no row and decides every trigger", %{dir: dir} = ctx do
      policy!(ctx, [@merge, @close])
      ask!(ctx, "ask:a1")
      ask!(ctx, "ask:a2")

      locked = Path.join(dir, "locked")
      File.mkdir_p!(locked)
      File.chmod!(locked, 0o555)
      on_exit(fn -> File.chmod(locked, 0o755) end)
      log = Path.join(locked, "decisions.tsv")

      assert [{"product", results}] = steward_run(ctx, shadow: true, log: log, now: @now)
      assert [note | decided] = records(results)

      assert note.entry == nil and note.kind == :note
      assert note.outcome =~ "no decision log"
      assert note.why =~ log

      assert length(decided) == 4
      assert Enum.count(decided, &(&1.kind == :act)) == 2
      assert Enum.count(decided, &(&1.why =~ "taken by")) == 2
      assert Enum.all?(records(results), &(&1.log == :none))
      refute File.exists?(log)
      refute_received {:steward, {:answer, _}, _}
    end
  end
end
