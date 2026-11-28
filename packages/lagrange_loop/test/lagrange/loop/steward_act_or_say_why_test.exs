defmodule Lagrange.Loop.StewardActOrSayWhyTest do
  # protects: coding-loop/FR-1612 an entry whose action needs a verb the host
  # lacks takes no trigger and is said once; coding-loop/FR-1613 an entry that
  # keeps failing one way backs off; coding-loop/FR-1614 a repository of the
  # stream no entry names is said once; coding-loop/FR-1615 a run that cannot
  # write its audit decides nothing.
  use Lagrange.Loop.Case, async: false

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.{Steward, Verdicts}
  alias Lagrange.Loop.Steward.{Digest, HostActions}

  @now ~U[2026-11-28 10:00:00Z]
  @no_runner "no model runner for the steward on this host"
  @options [
    id: "answer-overflow",
    action: :answer,
    repo: "product",
    trigger: [row: "ask", addressee: "orchestrator"],
    limits: [options: ["continue", "split", "rewrite"]]
  ]
  @split [
    id: "answer-split",
    action: :answer,
    repo: "product",
    trigger: [row: "ask", addressee: "steward"],
    limits: [answer: "split"]
  ]
  @rerun [id: "rerun-red", action: :rerun, repo: "product", trigger: [row: "classified"]]
  @full [rerun: {:error, "the heavy-run queue is full"}]

  defp ask!(ctx, id, addressee),
    do: row!(ctx, %{"row" => "ask", "id" => id, "run" => "run-" <> id, "addressee" => addressee})

  defp received(verb) do
    receive do
      {:steward, ^verb, id} -> [id | received(verb)]
    after
      0 -> []
    end
  end

  describe "a pass in one repository" do
    setup %{dir: dir}, do: {:ok, steward_setup(dir)}

    @tag scenario: "coding-loop/FR-1612/S1"
    test "an options answer is refused on a host with no model runner, a rule answer acts",
         ctx do
      policy!(ctx, [@options, @split])
      ask!(ctx, "ask:a1", "orchestrator")
      split = ask!(ctx, "ask:a2", "steward")
      lacks = [lacks: %{choose: @no_runner}]

      assert [{"refused:answer-overflow:choose", {:escalated, text}}, {_, "answer done"}] =
               pass(ctx, [now: @now] ++ lacks)

      assert [] = pass(ctx, [now: DateTime.add(@now, 300)] ++ lacks)

      refute_received {:steward, :choose, _}
      assert received({:answer, "split"}) == [split]
      assert text =~ "answer-overflow" and text =~ @no_runner

      assert [_start, _result] = rows = log_rows(ctx.log)
      assert Enum.all?(rows, &(&1["why"] =~ "answer-split"))
      refute Enum.any?(Verdicts.read(ctx.stream), &(&1["trigger"] == "ask:a1"))

      assert [%{"kind" => "refused", "text" => ^text}] = Digest.entries(ctx.root, @now)
    end

    @tag scenario: "coding-loop/FR-1612/S2"
    test "the host's actions lack the model runner, and a shadow pass lists the refusal", ctx do
      assert HostActions.lacks([]) == %{choose: @no_runner}
      assert HostActions.choose(%{}, ["split"], %{}) == {:error, @no_runner}

      policy!(ctx, [@options])
      ask!(ctx, "ask:a1", "orchestrator")

      results =
        Steward.pass(
          root: ctx.root,
          stream: ctx.stream,
          policy: ctx.policy,
          log: ctx.log,
          state: ctx.state,
          actions: HostActions,
          shadow: true,
          now: @now
        )

      assert [{"refused:answer-overflow", {:shadow, record}}] = results
      assert record.outcome == "would refuse"
      assert record.why =~ "answer-overflow" and record.why =~ @no_runner
      assert Digest.entries(ctx.root, @now) == []
    end

    @tag scenario: "coding-loop/FR-1613/S1"
    test "three failures with one reason stop the fourth trigger until the backoff ends", ctx do
      policy!(ctx, [@rerun])

      ids =
        for c <- ~w(a b c d) do
          commit = String.duplicate(c, 40)
          row!(ctx, %{"row" => "classified", "id" => "classified:#{c}:r1", "commit" => commit})
        end

      pass(ctx, now: @now, replies: @full)
      assert received(:rerun) == Enum.take(ids, 3)

      pass(ctx, now: DateTime.add(@now, 10 * 60), replies: @full)
      assert received(:rerun) == []

      pass(ctx, now: DateTime.add(@now, 16 * 60), replies: @full)
      assert [_one] = received(:rerun)

      assert [%{"kind" => "backoff", "text" => text}] = Digest.entries(ctx.root, @now)
      assert text =~ "rerun-red" and text =~ "the heavy-run queue is full"
    end

    test "a success ends the backoff of the entry", ctx do
      policy!(ctx, [@rerun])

      for c <- ~w(a b c d) do
        row!(ctx, %{"row" => "classified", "id" => "classified:#{c}:r1", "commit" => c})
      end

      pass(ctx, now: @now, replies: @full)
      assert length(received(:rerun)) == 3

      pass(ctx, now: DateTime.add(@now, 16 * 60))
      assert length(received(:rerun)) == 4
    end

    @tag scenario: "coding-loop/FR-1615/S1"
    test "a decision log the account cannot write stops the run before it decides",
         %{dir: dir} = ctx do
      policy!(ctx, [@split])
      ask!(ctx, "ask:a2", "steward")

      locked = Path.join(dir, "locked")
      File.mkdir_p!(locked)
      File.chmod!(locked, 0o555)
      on_exit(fn -> File.chmod(locked, 0o755) end)

      read_only = Path.join(dir, "read-only.tsv")
      File.write!(read_only, "date\n")
      File.chmod!(read_only, 0o444)
      on_exit(fn -> File.chmod(read_only, 0o644) end)

      for log <- [Path.join(locked, "decisions.tsv"), read_only] do
        assert [{_, [{"audit", {:error, text}}]}] = steward_run(ctx, log: log)
        assert text =~ log
      end

      refute_received {:steward, _, _}
      refute Enum.any?(Verdicts.read(ctx.stream), &(&1["row"] == "steward"))
      refute File.exists?(ctx.state)
    end
  end

  describe "a run over the repositories" do
    @land [
      id: "land-alpha",
      action: :land,
      repo: "alpha",
      trigger: [row: "verdict", gate: "prepush", status: "green"]
    ]

    @tag scenario: "coding-loop/FR-1614/S1"
    test "rows of a repository the policy does not name are reported once", %{dir: dir} do
      ctx = dir |> repos_setup() |> policy!([@land])
      batch = String.duplicate("a", 40)
      green_row!(ctx, "alpha", "prepush:alpha:r1", batch, %{"branches" => "lane/a"})
      green_row!(ctx, "gamma", "prepush:gamma:r1", batch)
      row!(ctx, %{"repo" => "delta", "row" => "steward", "id" => "steward:delta:1/start"})

      assert [{"alpha", [{_, "land done"}]}] = steward_run(ctx)
      steward_run(ctx)

      assert received(:land) == ["prepush:alpha:r1"]

      entries = Digest.entries(ctx.root, DateTime.utc_now())
      assert [%{"text" => text}] = Enum.filter(entries, &(&1["kind"] == "no entry"))

      assert text =~ "gamma"
      refute text =~ "delta"
    end
  end
end
