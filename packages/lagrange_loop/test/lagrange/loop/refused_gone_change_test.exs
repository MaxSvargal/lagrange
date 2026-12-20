# protects: coding-loop/FR-10176 a start refused because its change is gone withdraws its runs and items and is not retried
defmodule Lagrange.Loop.RefusedGoneChangeTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Inbox, Refusals, Runner}
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  @models "models: [coder: \"opus\", planner: \"opus\", reviewer: \"sonnet\", fallback: \"sonnet\"]"

  defp refuse!(root, change) do
    Runner.run(root, [change],
      mode: :code,
      base: "HEAD",
      preflight: [
        validate: fn _root, c ->
          {:error, "#{c} fails openspec validate --strict: Unknown item"}
        end
      ],
      prepare: false,
      agent: ScriptedAgent,
      agent_opts: [script: ScriptedAgent.start([])]
    )
  end

  defp waiting_run!(root, change) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "loop/#{change}"},
      action: :start
    )
    |> Ash.update!(%{ask: "which table?"}, action: :park)
  end

  defp open_items(root, change) do
    Item
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(change == ^change)
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-10176/S1"
  test "a gone change's runs and items end at once and the watch does not retry it",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned()}, config: "[plan_approval: :auto, #{@models}]")
    gone = waiting_run!(root, "gone")
    kept = waiting_run!(root, "c")

    Inbox.open(root, %{
      kind: "notice",
      addressee: "orchestrator",
      change: "gone",
      reason: "x",
      key: "k:gone"
    })

    Inbox.open(root, %{
      kind: "notice",
      addressee: "orchestrator",
      change: "c",
      reason: "y",
      key: "k:c"
    })

    assert {:refused, _} = refuse!(root, "gone")

    assert Ash.get!(TaskRun, gone.id).ask == "withdrawn: its change no longer exists"
    assert Ash.get!(TaskRun, kept.id).state == :waiting
    assert open_items(root, "gone") == []
    assert "k:c" in Enum.map(open_items(root, "c"), & &1.key)

    commit = git!(root, ["rev-parse", "HEAD"]) |> String.trim()
    later = DateTime.add(DateTime.utc_now(), 30, :day)

    assert %{held: true, until: nil, reason: reason} =
             Refusals.held(root, commit, later)[{"gone", "code"}]

    assert reason =~ "no longer exists"
  end

  @tag scenario: "coding-loop/FR-10176/S1"
  test "a refused start of a change that exists still backs off and retries", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()}, config: "[plan_approval: :auto, #{@models}]")
    run = waiting_run!(root, "c")

    assert {:refused, _} = refuse!(root, "c")
    assert Ash.get!(TaskRun, run.id).state == :waiting

    commit = git!(root, ["rev-parse", "HEAD"]) |> String.trim()
    later = DateTime.add(DateTime.utc_now(), 30, :day)
    assert %{held: false} = Refusals.held(root, commit, later)[{"c", "code"}]
  end
end
