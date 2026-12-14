defmodule Lagrange.Loop.BatchRuleArmsTest do
  # protects: with batch_rotate: :rule the runner alternates overlap and
  # affinity coder sessions, each joining and picking tasks under its own
  # rule and recording its arm; batch_rule: :overlap alone restores the old
  # order with no arm; status compares the rule arms and names the removal
  # rule once each arm holds 6 sessions and 10 closed tasks.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Status

  @batch "packages/lagrange_loop/lib/lagrange/loop/batch.ex"
  @plan "packages/lagrange_loop/lib/lagrange/loop/plan.ex"
  @run "packages/gatehouse/lib/gatehouse/run.ex"

  @s1 ["1.1 Edit `#{@batch}`", "1.2 Edit `#{@run}`", "1.3 Edit `#{@plan}`"]

  # Each task leaves a peak the next task's estimate does not fit beside, so
  # the budget ends each session (`coding-loop/FR-051`).
  defp run(dir, config) do
    body = tasks(Enum.map(@s1, &(&1 <> " {tokens: 50000}")))
    root = repo!(dir, %{"c" => %{tasks: body}}, config: config)
    steps = for f <- ~w(a b c), do: %{write: %{"lib/#{f}.ex" => f}, calls: [200_000]}
    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)
    {loop, script}
  end

  # The task ids each session ran, in order, from the scripted agent's
  # requests.
  defp sessions(script) do
    script
    |> ScriptedAgent.requests()
    |> Enum.map(fn r ->
      {r.session, hd(Regex.run(~r/## Task (\S+) of change/, r.prompt, capture: :all_but_first))}
    end)
    |> Enum.chunk_by(&elem(&1, 0))
    |> Enum.map(fn chunk -> Enum.map(chunk, &elem(&1, 1)) end)
  end

  @tag scenario: "coding-loop/FR-350/S1"
  test "the rule arms alternate", %{dir: dir} do
    {loop, script} = run(dir, "[batch_rotate: :rule, batch_tasks: 6]")

    assert sessions(script) == [["1.1"], ["1.2"], ["1.3"]]

    assert Enum.map(events(loop, "closed"), &{&1.data["task"], &1.data["arm"]}) ==
             [{"1.1", "overlap"}, {"1.2", "affinity"}, {"1.3", "overlap"}]

    assert Enum.map(events(loop, "turn"), &{&1.data["task"], &1.data["arm"]}) ==
             [{"1.1", "overlap"}, {"1.2", "affinity"}, {"1.3", "overlap"}]
  end

  @tag scenario: "coding-loop/FR-350/S5"
  test "the old rule restored", %{dir: dir} do
    {loop, script} = run(dir, "[batch_rule: :overlap]")

    assert sessions(script) == [["1.1"], ["1.2"], ["1.3"]]
    assert Enum.all?(events(loop, "closed") ++ events(loop, "turn"), &is_nil(&1.data["arm"]))
  end

  # Fixture events of one arm: `sessions` coder sessions holding `tasks`
  # closed tasks between them, round robin, each task one turn of
  # `tokens` and `ramp` ramp-up before any edit, the first `passed` tasks
  # passing first.
  defp arm(arm, sessions, tasks, tokens, ramp, passed) do
    Enum.flat_map(1..tasks, fn i ->
      session = "#{arm}-#{rem(i - 1, sessions)}"

      [
        %{
          kind: "turn",
          change: "c",
          loop_id: "l",
          data: %{
            "role" => "coder",
            "session" => session,
            "task" => "#{arm}.#{i}",
            "input" => tokens,
            "before_first_edit" => ramp,
            "edited" => false,
            "usage_reported" => true
          }
        },
        %{
          kind: "closed",
          change: "c",
          loop_id: "l",
          data: %{
            "task" => "#{arm}.#{i}",
            "arm" => arm,
            "session" => session,
            "tokens" => tokens,
            "cost_usd" => tokens / 100_000,
            "first_pass" => i <= passed,
            "repairs" => 0
          }
        }
      ]
    end)
  end

  defp status(events), do: Status.format([], [], Status.metrics(events))

  @tag scenario: "coding-loop/FR-350/S2"
  test "figures per rule arm" do
    # 80% of 12 tasks is no whole count: 10 of 12 (83%) and 16 of 20 (80%).
    text =
      status(
        arm("overlap", 7, 12, 900_000, 400_000, 10) ++
          arm("affinity", 6, 20, 300_000, 120_000, 16)
      )

    assert text =~
             "  overlap: 12 closed, 900000 tokens and $9.0 per closed task, first-pass 83%, repair rounds 0.00, 7 sessions, 400000 ramp-up per closed task"

    assert text =~
             "  affinity: 20 closed, 300000 tokens and $3.0 per closed task, first-pass 80%, repair rounds 0.00, 6 sessions, 120000 ramp-up per closed task"

    refute text =~ "affinity batching does not pay"
  end

  @tag scenario: "coding-loop/FR-350/S3"
  test "a worse affinity arm" do
    # 75% of 18 tasks is no whole count: 13 of 18 (72%).
    overlap = arm("overlap", 6, 10, 300_000, 100_000, 8)
    affinity = arm("affinity", 6, 18, 350_000, 100_000, 13)

    per_task = fn events ->
      closed = Enum.filter(events, &(&1.kind == "closed"))
      turns = Enum.filter(events, &(&1.kind == "turn"))
      div(Enum.sum(Enum.map(turns, & &1.data["input"])), length(closed))
    end

    assert {per_task.(overlap), per_task.(affinity)} == {300_000, 350_000}

    assert status(overlap ++ affinity) =~
             "  affinity batching does not pay: 350000 tokens per closed task in affinity sessions against 300000 in overlap sessions, first-pass 72% against 80%; set loop: [batch_rule: :overlap]"
  end

  @tag scenario: "coding-loop/FR-350/S4"
  test "too few sessions to judge" do
    text =
      status(
        arm("overlap", 6, 10, 300_000, 100_000, 8) ++ arm("affinity", 5, 18, 350_000, 100_000, 13)
      )

    assert text =~ "  affinity: 18 closed"
    refute text =~ "affinity batching does not pay"
  end
end
