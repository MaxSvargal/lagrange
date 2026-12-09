# protects: coding-loop/FR-1649 coding-loop/FR-1650 coding-loop/FR-1652 coding-loop/FR-2068 spend counts price, a reading turn meets a fixed round cap and records its first-edit round, an oversized task splits before it starts
defmodule Lagrange.Loop.CheapSessionsTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.{Config, Prompt}
  alias Lagrange.Loop.Store.Event
  alias Lagrange.Loop.Stand.ScriptedAgent

  @progress "openspec/changes/c/tasks.md"

  defp assistant(id, usage, tools) do
    %{
      "type" => "assistant",
      "message" => %{
        "id" => id,
        "usage" => usage,
        "content" =>
          Enum.map(tools, fn {name, input} ->
            %{"type" => "tool_use", "id" => "tu-#{id}-#{name}", "name" => name, "input" => input}
          end)
      }
    }
  end

  @tag scenario: "coding-loop/FR-2068/S1"
  test "a turn records the round of its first edit, nil without one" do
    usage = fn n -> %{"input_tokens" => n, "output_tokens" => 10} end
    read = {"Read", %{"file_path" => "lib/a.ex"}}

    edits = [
      assistant("m1", usage.(100), [read]),
      assistant("m2", usage.(200), [read]),
      assistant("m3", usage.(300), [{"Edit", %{"file_path" => "lib/a.ex"}}]),
      assistant("m4", usage.(400), [{"Write", %{"file_path" => "lib/b.ex"}}])
    ]

    reads = [assistant("m1", usage.(100), [read]), assistant("m2", usage.(200), [read])]

    assert Stream.figures(edits).first_edit_round == 3
    assert Stream.figures(reads).first_edit_round == nil
  end

  @tag scenario: "coding-loop/FR-1649/S1"
  test "the tokens before the first edit weigh by price, the raw sum beside them" do
    events = [
      assistant(
        "m1",
        %{
          "input_tokens" => 1000,
          "cache_creation_input_tokens" => 2000,
          "cache_read_input_tokens" => 100_000,
          "output_tokens" => 100
        },
        [{"Read", %{"file_path" => "lib/a.ex"}}]
      ),
      assistant(
        "m2",
        %{"input_tokens" => 10, "cache_read_input_tokens" => 103_000, "output_tokens" => 50},
        [{"Edit", %{"file_path" => "lib/a.ex"}}]
      )
    ]

    figures = Stream.figures(events)
    assert figures.before_first_edit == 1000 + 2500 + 10_000 + 500
    assert figures.before_first_edit_raw == 103_100
    assert figures.edited
  end

  @tag scenario: "coding-loop/FR-1649/S2"
  test "a spend hold names the weighted sum and the raw sum", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    for {kind, data} <- [
          {"closed", %{"task" => "0.1"}},
          {"turn",
           %{
             "input" => 0,
             "cache_creation" => 1_200_000,
             "cache_read" => 130_000_000,
             "output" => 300_000
           }}
        ],
        do:
          Ash.create!(Event, %{repo_root: root, change: "c", kind: kind, data: data},
            action: :record
          )

    reason = Lagrange.Loop.Spend.check(root, "c", Config.load(root))
    assert reason =~ "spent 16000000 tokens weighted by price (131500000 raw)"
    assert reason =~ "= 15840000"
  end

  @tag scenario: "coding-loop/FR-1650/S1"
  test "edit tools and committing or in-place Bash commands move a task, reads do not" do
    assert Stream.progress?(%{"name" => "Write", "input" => %{}})

    assert Stream.progress?(%{
             "name" => "Bash",
             "input" => %{"command" => "git -C /w commit -m x"}
           })

    assert Stream.progress?(%{
             "name" => "Bash",
             "input" => %{"command" => "sed -i s/a/b/ lib/a.ex"}
           })

    refute Stream.progress?(%{
             "name" => "Bash",
             "input" => %{"command" => "sed -n 1,40p lib/a.ex"}
           })

    refute Stream.progress?(%{"name" => "Bash", "input" => %{"command" => "git -C /w log -3"}})
    refute Stream.progress?(%{"name" => "Read", "input" => %{"file_path" => "lib/a.ex"}})
  end

  @tag scenario: "coding-loop/FR-1650/S2"
  test "the round cap defaults to 22 whatever the budget and is checked" do
    assert Config.idle_rounds(Config.validate([])) == 22
    assert Config.idle_rounds(Config.validate(session_tokens: 100_000)) == 22
    assert Config.idle_rounds(Config.validate(idle_rounds: 30)) == 30
    assert Config.idle_rounds(Config.validate(idle_rounds: false)) == nil

    assert_raise ArgumentError, ~r/idle_rounds: 0/, fn -> Config.validate(idle_rounds: 0) end
    assert Prompt.rounds_message(30) =~ "30 model rounds without an edit or a commit"
  end

  defp root!(dir, tasks, config),
    do: repo!(dir, %{"c" => %{tasks: tasks(tasks)}}, config: config)

  @partial %{
    "partial" => true,
    "done" => "read the reader and the writer",
    "not_done" => "the writer change",
    "fragile" => "nothing",
    "next" => "edit lib/a.ex at the writer"
  }

  @tag scenario: "coding-loop/FR-1650/S3"
  test "a turn past the round cap hands back and a fresh session continues from its note",
       %{dir: dir} do
    root =
      root!(
        dir,
        ["1.1 Build the lot"],
        "[session_tokens: 220_000, soft_share: 0.8, idle_rounds: 3]"
      )

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{calls: List.duplicate({1000, ["Read"]}, 5), soft_note: @partial},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    assert [%{data: overflow}] = events(loop, "overflow")
    assert overflow["kind"] == "rounds"
    assert overflow["outcome"] == "continue"
    assert overflow["reason"] =~ "passed 3 model rounds without an edit or commit"
    assert overflow["reason"] =~ "from its closing note"

    [first, second] = ScriptedAgent.requests(script)
    assert first.soft
    refute first.halted
    assert second.resume == nil
    refute second.session == first.session
    assert second.prompt =~ "edit lib/a.ex at the writer"

    [turn | _] = events(loop, "turn")
    assert turn.data["idle_capped"] == true
  end

  @tag scenario: "coding-loop/FR-1650/S4"
  test "a turn that keeps reading past the grace halts and continues fresh", %{dir: dir} do
    root =
      root!(
        dir,
        ["1.1 Build the lot"],
        "[session_tokens: 220_000, soft_share: 0.8, idle_rounds: 3]"
      )

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{calls: List.duplicate({1000, ["Read"]}, 40)},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    assert [%{data: overflow}] = events(loop, "overflow")
    assert overflow["kind"] == "rounds"
    assert overflow["outcome"] == "continue"
    assert overflow["reason"] =~ "from its handoff"

    [first, second] = ScriptedAgent.requests(script)
    assert first.halted
    assert second.resume == nil
  end

  @tag scenario: "coding-loop/FR-1650/S5"
  test "an edit sets the rounds back, so a working turn never meets the cap", %{dir: dir} do
    root =
      root!(
        dir,
        ["1.1 Build the lot"],
        "[session_tokens: 220_000, soft_share: 0.8, idle_rounds: 3]"
      )

    work = [{1000, ["Read"]}, {1000, ["Read"]}, {1000, ["Edit"]}]

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "done"}, calls: work ++ work ++ work ++ [{1000, ["Read"]}]}
      ])

    assert events(loop, "overflow") == []
    assert [%{soft: false, halted: false}] = ScriptedAgent.requests(script)
  end

  # A planner that writes `lines` under task `parent`'s line.
  defp planner(parent, lines) do
    %{
      run: fn request ->
        path = Path.join(request.cwd, @progress)
        body = path |> File.read!() |> String.split("\n")
        at = Enum.find_index(body, &String.contains?(&1, "] #{parent} "))
        {before, rest} = Enum.split(body, at + 1)
        File.write!(path, Enum.join(before ++ lines ++ rest, "\n"))
      end
    }
  end

  defp sub(id, tokens), do: "  - [ ] #{id} Write part #{id}. Verify its test. {tokens: #{tokens}}"

  @sizing "[session_tokens: 220_000, soft_share: 0.8, task_share: 0.25]"
  @big ["1.1 Build the lot {tokens: 350000}", "1.2 Then {tokens: 1000}"]

  @tag scenario: "coding-loop/FR-1652/S1"
  test "a task estimated over the soft share is split before its first coder turn", %{dir: dir} do
    root = root!(dir, @big, @sizing)

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        planner("1.1", [sub("1.1.1", 30_000), sub("1.1.2", 25_000)]),
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/c.ex" => "c"}},
        %{write: %{"lib/d.ex" => "d"}}
      ])

    [planner | coders] = ScriptedAgent.requests(script)
    assert planner.prompt =~ "Role: planner"
    assert planner.prompt =~ "Task 1.1 estimates 350000 tokens, more than the 176000 tokens"
    assert planner.prompt =~ "numbered from 1.1.1"
    assert length(coders) == 3

    assert [%{data: presplit}] = events(loop, "presplit")
    assert presplit["outcome"] == "split"
    assert presplit["subtasks"] == ["1.1.1", "1.1.2"]
    assert presplit["rest_tokens"] == 55_000
    assert presplit["soft"] == 176_000

    started = Enum.map(events(loop, "task_started"), & &1.data["task"])
    assert started == ["1.1.1", "1.1.2", "1.2"]

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    tasks = git!(root, ["show", "#{branch}:#{@progress}"])
    assert tasks =~ "- [x] 1.1 Build the lot"
    assert tasks =~ "- [x] 1.1.2 Write part 1.1.2"
  end

  @tag scenario: "coding-loop/FR-1652/S2"
  test "a split the plan check refuses is recorded and the task starts whole", %{dir: dir} do
    root = root!(dir, @big, @sizing)

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        planner("1.1", [sub("1.1.1", 100_000)]),
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/d.ex" => "d"}}
      ])

    assert length(ScriptedAgent.requests(script)) == 3
    assert [%{data: presplit}] = events(loop, "presplit")
    assert presplit["outcome"] == "whole"
    assert presplit["reason"] =~ "1.1.1 estimates 100000 tokens"

    assert Enum.map(events(loop, "task_started"), & &1.data["task"]) == ["1.1", "1.2"]
  end

  @tag scenario: "coding-loop/FR-1652/S3"
  test "a task that fits the soft share starts with no planner turn", %{dir: dir} do
    root = root!(dir, ["1.1 Build the lot {tokens: 170000}"], @sizing)

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert [request] = ScriptedAgent.requests(script)
    refute request.prompt =~ "Role: planner"
    assert events(loop, "presplit") == []
  end
end
