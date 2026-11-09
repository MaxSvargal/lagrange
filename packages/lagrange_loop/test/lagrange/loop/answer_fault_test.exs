defmodule Lagrange.Loop.AnswerFaultTest do
  # protects: a person's answer that cannot reach the agent leaves its run
  # waiting as it was, branch and kept diff included, and a second answer
  # delivers it.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.Runner

  @missing "lagrange-loop-no-such-cli"

  defp missing_cli,
    do: [
      agent: Cli,
      agent_opts: [executable: @missing],
      check: fn d, _, _, _ -> check(d) end
    ]

  defp parked!(dir, steps) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", "openspec/changes/c/scr/001-why.md" => "evidence"}}
        | steps
      ])

    [run] = runs(loop)
    {root, loop, script, run}
  end

  defp head(root, run), do: git!(root, ["rev-parse", run.branch])

  @tag scenario: "coding-loop/FR-250/S2"
  test "an answer the agent CLI cannot take leaves the run waiting as it was", %{dir: dir} do
    {root, loop, _script, parked} = parked!(dir, [])
    before = head(root, parked)

    assert {:error, text} =
             Runner.answer(root, String.slice(parked.id, 0, 8), "go on", missing_cli())

    assert text =~ "not delivered"
    assert text =~ @missing
    assert text =~ "still waits"

    [run] = runs(loop)
    assert run.state == :waiting
    assert {run.ask, run.ref, run.session_id} == {parked.ask, parked.ref, parked.session_id}
    assert head(root, run) == before
    assert git!(worktree(loop), ["status", "--porcelain"]) == ""
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "wip"
    assert [%{data: %{"answer" => "go on"}}] = events(loop, "answered")

    assert [%{data: %{"answer" => "go on", "delivered" => false, "reason" => reason}}] =
             events(loop, "harness_fault")

    assert reason =~ @missing
    refute reason =~ "agent_exit"
  end

  @tag scenario: "coding-loop/FR-250/S3"
  test "answering again with the CLI found resumes the session with the kept diff",
       %{dir: dir} do
    test = self()
    sees_a = fn req -> send(test, {:a, File.read(Path.join(req.cwd, "lib/a.ex"))}) end
    {root, loop, script, parked} = parked!(dir, [%{run: sees_a, write: %{"lib/a.ex" => "a"}}])
    id = String.slice(parked.id, 0, 8)

    {:error, _} = Runner.answer(root, id, "go on", missing_cli())

    assert {:ok, :converged} =
             Runner.answer(root, id, "use the sku",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _, _, _ -> check(d) end
             )

    assert_received {:a, {:ok, "wip"}}
    [_first, answer] = ScriptedAgent.requests(script)
    assert answer.resume == parked.session_id
    assert answer.prompt =~ "use the sku"
    assert [%{state: :converged}] = runs(loop)
  end

  @tag scenario: "coding-loop/FR-250/S4"
  test "a rewrite that cannot start reverts no stable part", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot", "1.2 Then"])}},
        config: "[session_tokens: 220_000, soft_share: 0.8]"
      )

    partial = %{
      "partial" => true,
      "done" => "half the lot",
      "not_done" => "the other half",
      "learned" => "lots are keyed by sku",
      "fragile" => "nothing",
      "next" => "write the rest",
      "stable_files" => ["lib/stock/lot.ex"],
      "rest_tokens" => 30_000
    }

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [
        %{
          write: %{
            "lib/r1.ex" => "RED",
            "lib/r2.ex" => "RED",
            "lib/r3.ex" => "RED",
            "lib/stock/lot.ex" => "lot"
          },
          calls: [100_000, 180_000, 181_000],
          soft_note: partial
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [parked, _] = runs(loop)
    assert parked.state == :waiting
    before = head(root, parked)

    assert {:error, text} =
             Runner.answer(
               root,
               String.slice(parked.id, 0, 8),
               "rewrite: the lot approach is wrong",
               missing_cli()
             )

    assert text =~ "not delivered"
    [run, _] = runs(loop)
    assert run.state == :waiting
    assert run.ask == parked.ask
    assert head(root, run) == before
    assert git!(worktree(loop), ["status", "--porcelain"]) == ""
  end
end
