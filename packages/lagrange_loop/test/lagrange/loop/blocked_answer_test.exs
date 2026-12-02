# protects: coding-loop/FR-740 an answer to a blocked run withdraws it with no coder turn
defmodule Lagrange.Loop.BlockedAnswerTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, Delivery}
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  @waits "waits for 101 to land, and it has an open task"

  defp ask_items(run), do: Enum.filter(Ash.read!(Item), &(&1.target == "ask:" <> run.id))

  @tag scenario: "coding-loop/FR-740/S1"
  test "an answer to a run waiting for another change withdraws it with no coder turn", %{
    dir: dir
  } do
    root =
      repo!(dir, %{
        "c" => %{tasks: tasks(["1.1 Edit `lib/a.ex` after `101` lands"])},
        "101" => %{tasks: tasks(["1.1 Edit `lib/b.ex`"])}
      })

    loop = Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :start)

    run =
      TaskRun
      |> Ash.create!(
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c"},
        action: :start
      )
      |> Ash.update!(%{ask: @waits}, action: :park)

    {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "ok")

    agent = fn _ -> flunk("the coder was started for a blocked run") end

    assert {:ok, :withdrawn} =
             Delivery.deliver(root, run.id,
               agent: ScriptedAgent,
               agent_opts: [script: ScriptedAgent.start([%{run: agent}])],
               check: fn _dir, _gate, _base, _opts -> flunk("a gate ran for a blocked run") end
             )

    run = Ash.get!(TaskRun, run.id)
    assert run.state == :failed
    assert run.ask == "withdrawn: blocked: #{@waits}; the picker takes the task again"
    assert events(loop, "answered") == []
    assert Enum.all?(ask_items(run), & &1.closed_at)
  end

  @tag scenario: "coding-loop/FR-740/S2"
  test "an answer to a question about the work resumes the coder", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", "openspec/changes/c/scr/001-why.md" => "evidence"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    [run] = runs(loop)

    # A design question that quotes a skip reason the task does not have.
    Lagrange.Loop.Repo.query!("UPDATE task_runs SET ask = $1 WHERE id = $2", [
      "lib/a.ex #{@waits}: keep option A or use option B?",
      Ecto.UUID.dump!(run.id)
    ])

    {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "use option B")

    _ =
      Delivery.deliver(root, run.id,
        agent: ScriptedAgent,
        agent_opts: [script: script],
        check: fn dir, _gate, _base, _opts -> check(dir) end
      )

    assert [%{data: %{"answer" => "use option B"}}] = events(loop, "answered")
    refute to_string(Ash.get!(TaskRun, run.id).ask) =~ "blocked:"
  end
end
