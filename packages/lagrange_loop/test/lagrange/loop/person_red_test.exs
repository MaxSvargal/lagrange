defmodule Lagrange.Loop.PersonRedTest do
  # protects: coding-loop/FR-524, a red only a person can clear parks the task
  # after its coder turn with one ask keyed by change and step, the coder never
  # sees a person-owned finding, and the watch waits while base and tree hold.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @held "registries peaked at 197 MB against its baseline of 17 MB"
  @fix "a person runs `mix gatehouse.memory --write`"

  # The scripted check plus a person-owned `registries` finding while a file
  # holds HELD.
  defp person_check(dir, _gate, _base, _opts) do
    check = check(dir)

    held =
      Path.wildcard(Path.join(dir, "**/*"))
      |> Enum.any?(&(File.regular?(&1) and File.read!(&1) =~ "HELD"))

    if held do
      finding = %{
        step: "registries",
        file: nil,
        line: nil,
        message: @held,
        fix: @fix,
        owner: :person
      }

      findings = Enum.map(check.findings, &Map.put(&1, :owner, :agent)) ++ [finding]

      %{
        check
        | passed: false,
          findings: findings,
          failing: Enum.uniq(Enum.map(findings, & &1.step))
      }
    else
      check
    end
  end

  defp person_items(root, change) do
    for i <- Inbox.items(root),
        i.addressee == "person",
        i.change == change,
        is_nil(i.closed_at),
        do: i
  end

  defp run(root, steps), do: run_loop(root, ["c"], steps, check: &person_check/4)

  defp one(tasks), do: %{"c" => %{tasks: tasks(tasks)}}

  @tag scenario: "coding-loop/FR-524/S1"
  test "a memory baseline red parks after the turn, not before it", %{dir: dir} do
    root = repo!(dir, one(["1.1 One"]), files: %{"lib/held.ex" => "HELD"})

    {{:ok, :waiting, loop}, script} = run(root, [%{write: %{"lib/a.ex" => "a"}}])

    assert [_turn] = ScriptedAgent.requests(script)
    assert events(loop, "repair") == []
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "registries"

    assert [item] = person_items(root, "c")
    assert item.key == "person-red:c:registries"

    for text <- ["registries", "197 MB", "17 MB", "mix gatehouse.memory --write"],
        do: assert(item.reason =~ text)
  end

  @tag scenario: "coding-loop/FR-524/S2"
  test "the same red after a turn parks with the same ask and no repair", %{dir: dir} do
    root = repo!(dir, one(["1.1 One"]))

    {{:ok, :waiting, loop}, script} = run(root, [%{write: %{"lib/a.ex" => "HELD"}}])

    assert length(ScriptedAgent.requests(script)) == 1
    assert events(loop, "repair") == []
    assert [%{state: :waiting}] = runs(loop)
    assert [%{key: "person-red:c:registries"}] = person_items(root, "c")
  end

  @tag scenario: "coding-loop/FR-524/S3"
  test "a second park on the same step opens no second item", %{dir: dir} do
    root = repo!(dir, one(["1.1 One", "1.2 Two"]), files: %{"lib/held.ex" => "HELD"})

    Inbox.open(root, %{
      kind: "person_red",
      addressee: "person",
      change: "c",
      task: "1.1",
      reason: "registries is red",
      key: "person-red:c:registries"
    })

    {{:ok, :waiting, _loop}, _script} = run(root, [])

    assert [%{key: "person-red:c:registries"}] = person_items(root, "c")
  end

  @tag scenario: "coding-loop/FR-524/S4"
  test "the repair prompt carries the agent's finding and not the person's", %{dir: dir} do
    root = repo!(dir, one(["1.1 One"]))

    {_result, script} =
      run(root, [
        %{write: %{"lib/a.ex" => "RED", "lib/b.ex" => "HELD"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    [_first, repair | _] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "RED marker"
    refute repair.prompt =~ "registries"
  end

  @tag scenario: "coding-loop/FR-524/S4"
  test "the first prompt carries no start finding and not the person's", %{dir: dir} do
    root = repo!(dir, one(["1.1 One"]), files: %{"lib/a.ex" => "RED", "lib/b.ex" => "HELD"})

    {{:ok, :waiting, _loop}, script} = run(root, [%{write: %{"lib/a.ex" => "a"}}])

    [first] = ScriptedAgent.requests(script)
    refute first.prompt =~ "RED marker"
    refute first.prompt =~ "registries"
    assert [%{key: "person-red:c:registries"}] = person_items(root, "c")
  end

  # A code loop of `change` whose task 1.1 parked on a person-owned red at the
  # base commit `base`, with its person item open.
  defp parked!(root, change, base) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", commit: base},
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "b"},
        action: :start
      )

    ask = "registries is red and only a person can clear it"
    run = Ash.update!(run, %{ask: ask, ref: "refs/loop/x/1.1"}, action: :park)

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        task_run_id: run.id,
        repo_root: root,
        change: change,
        task: "1.1",
        kind: "verdict",
        data: %{
          "task" => "1.1",
          "verdict" => "waiting",
          "ask" => ask,
          "person_red" => ["registries"],
          "base" => base,
          "tree" => git!(root, ["rev-parse", "#{base}:openspec/changes/#{change}"])
        }
      },
      action: :record
    )

    Ash.update!(loop, %{outcome: :waiting}, action: :finish)

    Inbox.open(root, %{
      kind: "person_red",
      addressee: "person",
      change: change,
      task: "1.1",
      reason: ask,
      key: "person-red:#{change}:registries"
    })

    {loop, run}
  end

  @tag scenario: "coding-loop/FR-524/S5"
  test "the watch waits for the person until the base moves", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 One"])})})
    base = git!(root, ["rev-parse", "HEAD"])
    {_loop, run} = parked!(root, "c", base)

    assert tick(root).start == []
    assert tick(root).start == []
    refute_received {:started, _, _, _}

    write!(root, "lib/fix.ex", "fix")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move main"])

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], _opts}
    assert Ash.get!(TaskRun, run.id).state != :waiting
  end
end
