defmodule Lagrange.Loop.StewardAskRulesTest do
  # protects: coding-loop/FR-1653 the steward answers the common asks by rule,
  # each with its own trigger and text, only open asks, within its caps;
  # coding-loop/FR-1654 it closes an ask its run can no longer take;
  # coding-loop/FR-1655 a rule entry acts only after one shadow pass of its own;
  # coding-loop/FR-1656 the host's answer and close decide in the ask's own repository.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Steward.{AskRules, Digest, HostActions, Policy}
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  @now ~U[2026-11-28 10:00:00Z]
  @conflict "the base origin/main moved and conflicts with branch loop/c/1 in: lib/a.ex, mix.lock; " <>
              "merge origin/main into the branch resolving these paths, then answer"
  @split "overflow: split the rest of task 3.1 around what is done (the rest's estimate 550000 " <>
           "does not fit 176000 tokens of a new session)"
  @fits "overflow: choose continue, split or rewrite for task 2.2 (the rest fits but the kept tree " <>
          "holds 25 blocking findings; a planner or reviewer chooses continue, split or rewrite)"
  @harness "the gate failed and named no step, a harness fault (harness): its log /tmp/g.log, its " <>
             "last lines:\nx\nfix the harness, then answer with mix lagrange.loop answer"

  defp entry(id, action, rule, limits \\ []),
    do: [
      id: id,
      action: action,
      repo: "product",
      trigger: [row: "ask", addressee: "orchestrator"],
      limits: [rule: rule] ++ limits
    ]

  defp ask(id, text, extra \\ %{}),
    do:
      Map.merge(
        %{
          "row" => "ask",
          "id" => id,
          "run" => "run-" <> id,
          "repo" => "product",
          "addressee" => "orchestrator",
          "change" => "c",
          "task" => "2.1",
          "ask" => text
        },
        extra
      )

  defp ask!(ctx, id, text, extra \\ %{}), do: row!(ctx, ask(id, text, extra))

  defp tasks!(ctx, text) do
    write!(ctx.root, "openspec/changes/c/tasks.md", text)
    git!(ctx.root, ["add", "-A"])
    git!(ctx.root, ["commit", "-q", "-m", "tasks"])
  end

  # The queries this process sends to the loop's database while `fun` runs.
  defp queries(fun) do
    id = {__MODULE__, self()}
    event = [:lagrange, :loop, :repo, :query]
    :ok = :telemetry.attach(id, event, &__MODULE__.sent/4, self())
    fun.()
    :telemetry.detach(id)
    drain(0)
  end

  def sent(_event, _took, _meta, pid), do: if(self() == pid, do: send(pid, :query))

  defp drain(n) do
    receive do
      :query -> drain(n + 1)
    after
      0 -> n
    end
  end

  defp received(verb) do
    receive do
      {:steward, {^verb, text}, id} -> [{id, text} | received(verb)]
    after
      0 -> []
    end
  end

  defp later(n), do: [now: DateTime.add(@now, n * 300)]

  describe "the rules" do
    setup %{dir: dir}, do: {:ok, steward_setup(dir)}

    # protects: coding-loop/FR-2045 an in-progress earlier task is open.
    @tag scenario: "coding-loop/FR-2045/S2"
    test "coding-loop/FR-2045/S2 an in-progress earlier task keeps a waiting task waiting",
         ctx do
      tasks!(ctx, "## 1\n\n- [x] 1.1 A\n- [~] 1.2 B\n- [ ] 2.1 C\n")
      blocked = ask("b", "blocked: task 2.1: Task 2.1 depends on task 1.2, which is not done")

      assert {:answer, wait} = AskRules.decide("waits_on_task", blocked, [], ctx.root)
      assert wait =~ "task 1.2 of c is still open on main"
    end

    @tag scenario: "coding-loop/FR-1653/S1"
    test "each rule answers its own kind of ask, and only it", ctx do
      tasks!(ctx, "## 1\n\n- [x] 1.1 A\n- [ ] 1.2 B\n- [ ] 2.1 C\n")

      assert {:answer, text} = AskRules.decide("base_conflict", ask("a", @conflict), [], ctx.root)
      assert text =~ "merge origin/main (the ref, not a sha) into loop/c/1"
      assert text =~ "resolve lib/a.ex, mix.lock"

      blocked = ask("b", "blocked: task 2.1: Task 2.1 depends on task 1.2, which is not done")
      assert {:answer, wait} = AskRules.decide("waits_on_task", blocked, [], ctx.root)
      assert wait =~ "task 1.2 of c is still open on main" and wait =~ "make no edit"

      later = ask("b2", "blocked: task 2.1: it needs task 3.1 first")
      assert AskRules.decide("waits_on_task", later, [], ctx.root) == nil

      fault = ask("h", @harness)
      green = %{"row" => "verdict", "id" => "v1", "repo" => "product", "status" => "green"}
      assert AskRules.decide("harness_fixed", fault, [fault], ctx.root) == nil
      assert {:answer, rerun} = AskRules.decide("harness_fixed", fault, [fault, green], ctx.root)
      assert rerun =~ "the gate row v1 passed after this ask"
      assert AskRules.decide("harness_fixed", fault, [green, fault], ctx.root) == nil

      assert {:answer, "split: " <> split} =
               AskRules.decide("overflow", ask("o", @split), [], ctx.root)

      assert split =~ "550000 does not fit 176000" and split =~ "task 3.1"

      assert {:answer, "continue: " <> _} =
               AskRules.decide("overflow", ask("o2", @fits), [], ctx.root)

      for rule <- AskRules.answers(),
          other <- [@conflict, @split, @harness],
          rule_kind(other) != rule,
          do:
            assert(
              AskRules.decide(rule, ask("x", other), [], ctx.root) == nil,
              "#{rule}: #{other}"
            )

      tasks!(ctx, "## 1\n\n- [x] 1.1 A\n- [x] 1.2 B\n- [ ] 2.1 C\n")
      assert {:answer, go} = AskRules.decide("waits_on_task", blocked, [], ctx.root)
      assert go =~ "task 1.2 of c is ticked on main" and go =~ "go on with task 2.1"
    end

    @tag scenario: "coding-loop/FR-1653/S1"
    test "the policy refuses a rule its action does not know", ctx do
      policy!(ctx, [entry("r", :answer, "no_answer")])
      assert {:error, text} = Policy.read(ctx.policy)
      assert text =~ "rule \"no_answer\" is none of base_conflict"

      policy!(ctx, [entry("r", :rerun, "overflow")])
      assert {:error, _} = Policy.read(ctx.policy)

      policy!(ctx, [[id: "c", action: :close, repo: "product", trigger: [row: "ask"]]])
      assert {:error, _} = Policy.read(ctx.policy)
    end
  end

  describe "the heavy_seat rule" do
    setup %{dir: dir}, do: {:ok, steward_setup(dir)}

    @tag scenario: "coding-loop/FR-10016/S1"
    test "a heavy check on a seat is authorised by standing rule, nothing else is", ctx do
      prepush =
        ask(
          "r207",
          "blocked: task 3.2: needs_person: authorise a heavy prepush measurement on a seat of " <>
            "the loop host (evidence: mix prepush exits 77, gates/FR-1580; deploy notes say so)"
        )

      build =
        ask(
          "r203",
          "blocked: task 5.1: needs_person: authorise a compiled test build on a seat " <>
            "(evidence: lagrange-lane-run resher files:test/a_test.exs)"
        )

      assert {:answer, text} = AskRules.decide("heavy_seat", prepush, [], ctx.root)
      assert text =~ "authorised by standing rule" and text =~ "finish task 3.2"
      assert text =~ "start none" and String.ends_with?(text, "(steward rule heavy_seat)")
      assert {:answer, other} = AskRules.decide("heavy_seat", build, [], ctx.root)
      assert other =~ "finish task 5.1"

      for text <- [
            "blocked: task 4.2: needs_person: record a measurement on the loop host after the " <>
              "deploy (evidence: tasks.md:12)",
            "blocked: task 2.1: needs_person: approve a converge of loop_host on the seat host " <>
              "(evidence: tasks.md:3)",
            "blocked: task 2.1: needs_person: authorise sudo for the heavy seat (evidence: x)",
            "blocked: task 2.1: needs_person: approve the contract (evidence: contract.yaml:1)",
            "blocked: task 2.1: missing_machine: a heavy seat (evidence: ssh: no route)",
            @conflict,
            @split,
            @harness
          ],
          do: assert(AskRules.decide("heavy_seat", ask("n", text), [], ctx.root) == nil, text)

      policy!(ctx, [entry("heavy", :answer, "heavy_seat")])
      assert {:ok, _} = Policy.read(ctx.policy)
    end
  end

  defp rule_kind(@conflict), do: "base_conflict"
  defp rule_kind(@split), do: "overflow"
  defp rule_kind(@harness), do: "harness_fixed"

  describe "a pass with rule entries" do
    setup %{dir: dir}, do: {:ok, steward_setup(dir)}

    @tag scenario: "coding-loop/FR-1653/S2"
    test "a live rule answers each open ask once, never a closed one, within its caps", ctx do
      policy!(ctx, [entry("conflicts", :answer, "base_conflict", per_run: 1)], answers_per_day: 2)
      ask!(ctx, "ask:a", @conflict)
      ask!(ctx, "ask:gone", @conflict)
      row!(ctx, %{"row" => "closed", "id" => "closed:gone", "run" => "run-ask:gone"})

      pass(ctx, now: @now)
      assert received(:answer) == []

      pass(ctx, later(1))
      assert [{"ask:a", text}] = received(:answer)
      assert text =~ "steward rule base_conflict"

      pass(ctx, later(2))
      assert received(:answer) == []

      ask!(ctx, "ask:a2", @conflict, %{"run" => "run-ask:a"})
      assert [{"conflicts|ask:a2", {:escalated, why}}] = pass(ctx, later(3))
      assert why =~ "answered run run-ask:a 1 times"

      ask!(ctx, "ask:b", @conflict)
      ask!(ctx, "ask:c", @conflict)
      pass(ctx, later(4))
      assert [{"ask:b", _}] = received(:answer)
      assert Enum.any?(Digest.entries(ctx.root, @now), &(&1["kind"] == "budget"))
    end

    @tag scenario: "coding-loop/FR-1653/S3"
    test "closed asks cost a pass no read of the database", ctx do
      policy!(ctx, [entry("conflicts", :answer, "base_conflict")])
      pass(ctx, now: @now)
      idle = queries(fn -> pass(ctx, later(1)) end)

      for n <- 1..12 do
        ask!(ctx, "ask:#{n}", @conflict)
        row!(ctx, %{"row" => "closed", "id" => "closed:#{n}", "run" => "run-ask:#{n}"})
      end

      assert queries(fn -> pass(ctx, later(2)) end) == idle

      ask!(ctx, "ask:open", @conflict)
      assert queries(fn -> pass(ctx, later(3)) end) > idle
    end

    @tag scenario: "coding-loop/FR-1654/S1"
    test "an ask whose task main already ticked is closed, an open one is not", ctx do
      tasks!(ctx, "## 1\n\n- [x] 1.1 A\n- [ ] 1.2 B\n")
      policy!(ctx, [entry("stale", :close, "no_answer")])
      ask!(ctx, "ask:done", "blocked: task 1.1: anything", %{"task" => "1.1"})
      ask!(ctx, "ask:open", "blocked: task 1.2: anything", %{"task" => "1.2"})

      pass(ctx, now: @now)
      pass(ctx, later(1))

      assert [{"ask:done", why}] = received(:close)
      assert why =~ "task 1.1 of c is ticked on main" and why =~ "steward rule no_answer"
    end

    @tag scenario: "coding-loop/FR-1655/S1"
    test "a rule entry decides in shadow first, goes live after, and a changed entry starts over",
         ctx do
      policy!(ctx, [entry("fit", :answer, "overflow")])
      ask!(ctx, "ask:o1", @split)

      assert [{"fit|ask:o1", {:shadow, record}}] = pass(ctx, now: @now)
      assert record.kind == :act and record.outcome =~ "would answer"
      assert received(:answer) == []
      assert Enum.any?(log_rows(ctx.log), &(&1["what"] =~ "shadow answer"))

      pass(ctx, later(1))
      assert [{"ask:o1", "split: " <> _}] = received(:answer)

      assert [%{"kind" => "promoted", "text" => promoted}] =
               Enum.filter(Digest.entries(ctx.root, @now), &(&1["kind"] == "promoted"))

      assert promoted =~ "fit goes live"

      policy!(ctx, [entry("fit", :answer, "overflow", per_run: 5)])
      ask!(ctx, "ask:o2", @fits)
      pass(ctx, later(2))
      assert received(:answer) == []
      pass(ctx, later(3))
      assert [{"ask:o2", "continue: " <> _}] = received(:answer)
    end
  end

  describe "the host's verbs" do
    defp parked!(root, change) do
      loop =
        Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main", kind: "code"},
          action: :start
        )

      run =
        Ash.create!(
          TaskRun,
          %{
            loop_id: loop.id,
            repo_root: root,
            change: change,
            task: "1.1",
            branch: "loop/#{change}/x"
          },
          action: :start
        )

      Ash.update!(loop, %{outcome: :waiting}, action: :finish)
      Ash.update!(run, %{ask: "blocked: task 1.1: x"}, action: :park)
    end

    @tag scenario: "coding-loop/FR-1656/S1"
    test "an answer and a close decide the run in the ask's own repository", %{dir: dir} do
      root = Path.join(dir, "loops/product")
      steward = %{root: Path.join(dir, "steward/product"), opts: []}
      one = parked!(root, "c")
      two = parked!(root, "d")

      trigger = &%{"id" => "ask:" <> &1.id, "run" => &1.id, "root" => root}

      assert {:ok, %{result: "answer recorded"}} =
               HostActions.answer(trigger.(one), "go on", steward)

      assert [%{decision: "go on"}] =
               Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> one.id))

      assert {:ok, %{result: "closed"}} =
               HostActions.close(trigger.(two), "task 1.1 is on main", steward)

      assert "withdrawn: task 1.1 is on main" = Ash.get!(TaskRun, two.id).ask
    end
  end
end
