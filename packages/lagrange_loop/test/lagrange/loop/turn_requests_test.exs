# protects: coding-loop/FR-2180 each turn kind sends the request it sent before it became a declaration
defmodule Lagrange.Loop.TurnRequestsTest do
  # The recordings under `test/fixtures/turn_requests/` were taken from the
  # runner before any turn kind moved into a declaration (task 1.1 of
  # `declare-each-turn-kind-once`). Each test drives one kind's turn for a
  # fixture task with the scripted agent and compares the request it sent,
  # with the temp folder, commit ids and loop ids replaced by placeholders,
  # byte for byte. `LAGRANGE_RECORD_TURN_REQUESTS=1` writes the recordings
  # instead; only a change that means to alter a request records again.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner

  @fixtures Path.expand("../../fixtures/turn_requests", __DIR__)

  defp red(n), do: %{write: %{"lib/r#{n}.ex" => "RED"}, delete: ["lib/r#{n - 1}.ex"]}

  defp requests(script), do: ScriptedAgent.requests(script)

  # The request as the agent received it, in the fields a kind declares, in
  # one fixed order: a small map prints its atom keys in the order the VM
  # created the atoms, which differs between runs, so the fields are a
  # keyword list printed as the map they were recorded as.
  @fields [:system, :prompt, :tools, :settings, :schema, :model]

  defp shape(request, dir) do
    for(key <- @fields, Map.has_key?(request, key), do: {key, Map.fetch!(request, key)})
    |> inspect(pretty: true, limit: :infinity, printable_limit: :infinity, width: 100)
    |> String.replace_prefix("[", "%{")
    |> String.replace_suffix("]", "}")
    |> String.replace(dir, "<tmp>")
    |> String.replace(~r/(?<![0-9a-f])[0-9a-f]{40}(?![0-9a-z])/, "<sha>")
    |> String.replace(
      ~r/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/,
      "<id>"
    )
    |> String.replace(~r/loop\/c\/[0-9a-f]{8}/, "loop/c/<id>")
    |> String.replace(~r/refs\/loop\/[^\s`]+/, "refs/loop/<ref>")
    |> String.replace(~r/(?<![0-9a-f])(?=[a-f]*[0-9])[0-9a-f]{7,12}(?![0-9a-z])/, "<short>")
    |> Kernel.<>("\n")
  end

  defp recorded!(kind, request, dir) do
    path = Path.join(@fixtures, "#{kind}.txt")
    got = shape(request, dir)

    if System.get_env("LAGRANGE_RECORD_TURN_REQUESTS") == "1" do
      File.mkdir_p!(@fixtures)
      File.write!(path, got)
    end

    assert {kind, got} == {kind, File.read!(path)}
  end

  defp answer(root, run, script, text) do
    Runner.answer(root, String.slice(run.id, 0, 8), text,
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _g, _b, _o -> check(d) end
    )
  end

  defp land!(root, files) do
    for {path, body} <- files, do: write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land"])
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "first, next, repair, restart and escalate send their recorded requests", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}},
        config: "[batch_tasks: 6, models: [coder: \"opus\", fallback: \"sonnet\"]]"
      )

    steps = [
      red(1),
      red(2),
      red(3),
      %{write: %{"lib/a.ex" => "a"}, delete: ["lib/r3.ex"]},
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :converged, _loop}, script} = run_loop(root, ["c"], steps)
    [first, repair, _r2, restart, next] = requests(script)

    recorded!("first", first, dir)
    recorded!("repair", repair, dir)
    recorded!("restart", restart, dir)
    recorded!("next", next, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "escalate sends its recorded request", %{dir: dir} do
    config =
      ~s([models: [coder: "opus", fallback: "haiku", mechanical: "sonnet", standard_reviewer: "haiku"], tiers: [standard: [model: "opus"]]])

    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One {tier: mechanical}"])}}, config: config)

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "RED 1"}},
        %{write: %{"lib/a.ex" => "RED 2"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    [_, _, escalate] = requests(script)
    recorded!("escalate", escalate, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "continue sends its recorded request", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 220_000, soft_share: 0.8]"
      )

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 230_000, 240_000]},
        %{write: %{"lib/b.ex" => "done"}}
      ])

    [_, continue] = requests(script)
    recorded!("continue", continue, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "blocked sends its recorded request", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    machine = %{
      "done" => "nothing",
      "fragile" => "nothing",
      "next" => "wait",
      "blocked" => %{"kind" => "data_loss", "text" => "drops the users table", "evidence" => ""}
    }

    {{:ok, :waiting, _loop}, script} =
      run_loop(root, ["c"], [%{note: machine}, %{note: machine}])

    [_, blocked] = requests(script)
    recorded!("blocked", blocked, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "answer sends its recorded request", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", "openspec/changes/c/scr/001-why.md" => "evidence"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    [run] = runs(loop)
    assert {:ok, :converged} = answer(root, run, script, "use the sku")
    [_, answer] = requests(script)
    recorded!("answer", answer, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "rewrite sends its recorded request", %{dir: dir} do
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

    {{:ok, :waiting, loop}, script} =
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
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/a.ex" => "a"}, delete: ["lib/r1.ex", "lib/r2.ex", "lib/r3.ex"]}
      ])

    parked = Enum.find(runs(loop), &(&1.state == :waiting))
    assert {:ok, _} = answer(root, parked, script, "rewrite: the lot approach is wrong")
    [_, _, rewrite] = requests(script)
    recorded!("rewrite", rewrite, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "conflict sends its recorded request", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/app.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
      })

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/app.ex" => "loop side\n"}},
        %{
          write: %{
            "lib/b.ex" => "wip",
            "openspec/changes/c/scr/001-needs-the-base.md" => "evidence: needs the base"
          }
        },
        %{note: :none}
      ])

    land!(root, %{"lib/app.ex" => "main side\n"})
    parked = Enum.find(runs(loop), &(&1.state == :waiting))
    _ = answer(root, parked, script, "merge the base and resolve")
    [_, _, conflict] = requests(script)
    recorded!("conflict", conflict, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "merge sends its recorded request", %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
        },
        config: "[standing: [base_moved: :merge]]",
        files: %{"lib/a.ex" => "a0\n"}
      )

    File.mkdir_p!(Path.join(dir, "verdicts"))

    merge = %{
      run: fn r ->
        write!(r.cwd, "lib/a.ex", "both\n")
        git!(r.cwd, ["add", "-A"])
        git!(r.cwd, ["commit", "-q", "--no-edit"])
      end
    }

    {{:ok, _, _loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "loop\n"},
          run: fn _ -> land!(root, %{"lib/a.ex" => "main\n"}) end
        },
        merge,
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [_, merge_turn | _] = requests(script)
    recorded!("merge", merge_turn, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "plan_split sends its recorded request", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot", "1.2 Then {tokens: 1000}"])}},
        config:
          "[session_tokens: 220_000, soft_share: 0.8, task_share: 0.25, standing: [overflow: :split]]"
      )

    File.mkdir_p!(Path.join(dir, "verdicts"))
    progress = "openspec/changes/c/tasks.md"

    planner = %{
      run: fn request ->
        path = Path.join(request.cwd, progress)
        body = path |> File.read!() |> String.split("\n")
        at = Enum.find_index(body, &String.contains?(&1, "] 1.1 "))
        {before, rest} = Enum.split(body, at + 1)
        subs = ["  - [ ] 1.1.1 Write part 1.1.1. Verify its test. {tokens: 30000}"]
        File.write!(path, Enum.join(before ++ subs ++ rest, "\n"))
      end
    }

    overflow = %{
      write: %{"lib/a.ex" => "wip"},
      calls: [100_000, 180_000, 181_000],
      soft_note: %{
        "partial" => true,
        "done" => "half",
        "not_done" => "the other half",
        "fragile" => "nothing",
        "next" => "write the rest"
      }
    }

    {{:ok, _, _loop}, script} =
      run_loop(root, ["c"], [
        overflow,
        planner,
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/c.ex" => "c"}}
      ])

    [_, split | _] = requests(script)
    assert split.prompt =~ "Role: planner"
    recorded!("plan_split", split, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S1"
  test "review sends its recorded request", %{dir: dir} do
    req = "x/FR-#{200 + 1}"

    spec = """
    ## ADDED Requirements

    ### Requirement: `#{req}` - a level

    The app SHALL keep a level.

    #### Scenario: kept {##{req}/S1}
    - **WHEN** an item is saved
    - **THEN** its level is kept
    """

    root =
      repo!(
        dir,
        %{
          "c" =>
            planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex`"]), spec: spec})
        },
        config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
      )

    review = ScriptedAgent.start([verdict("pass")])

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c.ex" => "ok"}}], review: review)

    [request] = requests(review)
    recorded!("review", request, dir)
  end

  @tag scenario: "coding-loop/FR-2180/S3"
  test "a repaired then restarted task keeps its repair and restart events", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
      )

    steps = [red(1), red(2), red(3), %{write: %{"lib/a.ex" => "a"}, delete: ["lib/r3.ex"]}]
    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], steps)

    assert Enum.map(events(loop, "repair"), & &1.data) == [
             %{"task" => "1.1", "round" => 1},
             %{"task" => "1.1", "round" => 2}
           ]

    assert Enum.map(events(loop, "restart"), & &1.data) == [
             %{"task" => "1.1", "model" => "sonnet"}
           ]
  end
end
