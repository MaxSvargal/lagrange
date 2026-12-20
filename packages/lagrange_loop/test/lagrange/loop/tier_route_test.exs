defmodule Lagrange.Loop.TierRouteTest do
  # protects: coding-loop/FR-2157 one table maps a task's tier to its model and effort, picks the reviewer, ends batches and escalates
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Config
  alias Lagrange.Loop.Store.Event

  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp change(lines, radius \\ "coupled"),
    do:
      planned("status: approved\nland: whole\n", %{
        tasks: tasks(lines),
        radius: radius,
        spec: @spec_text
      })

  defp edits(n), do: for(i <- 1..n, do: %{write: %{"lib/c#{i}.ex" => "ok #{i}"}})

  defp launched(script),
    do: for(r <- ScriptedAgent.requests(script), do: {r.model[:model], r.model[:effort]})

  @tag scenario: "coding-loop/FR-2157/S1"
  test "each tier launches on its entry and an untiered task takes the review to the reviewer entry",
       %{dir: dir} do
    lines = [
      "1.1 Edit `lib/c1.ex` {tier: mechanical} {tokens: 1000}",
      "1.2 Edit `lib/c2.ex` {tier: standard} {tokens: 1000}",
      "1.3 Edit `lib/c3.ex` for `fixture-x/FR-201/S1` {tier: deep} {tokens: 1000}",
      "1.4 Edit `lib/c4.ex` {tokens: 1000}"
    ]

    root = repo!(dir, %{"c" => change(lines)})
    config = Config.load(root)
    assert Config.tier(config, :gate, :coupled) == :runner
    assert Config.model(config, :planner, :coupled)[:model] == "opus"

    review = ScriptedAgent.start([verdict("pass")])
    {{:ok, :converged, _}, script} = run_loop(root, ["c"], edits(4), review: review)

    assert Enum.sort(launched(script)) ==
             Enum.sort([
               {"haiku", "medium"},
               {"sonnet", "medium"},
               {"opus", "high"},
               {"opus", nil}
             ])

    assert [%{model: reviewer}] = ScriptedAgent.requests(review)
    assert reviewer[:model] == "sonnet"
  end

  @tag scenario: "coding-loop/FR-2157/S5"
  test "a change of mechanical and standard tasks is reviewed on opus at medium, one deep task takes the reviewer entry",
       %{dir: dir} do
    standard = [
      "1.1 Edit `lib/c1.ex` {tier: mechanical} {tokens: 1000}",
      "1.2 Edit `lib/c2.ex` {tier: standard} {tokens: 1000}"
    ]

    root = repo!(Path.join(dir, "a"), %{"c" => change(standard)})
    review = ScriptedAgent.start([verdict("pass")])
    {{:ok, :converged, _}, _} = run_loop(root, ["c"], edits(2), review: review)
    assert [%{model: model}] = ScriptedAgent.requests(review)
    assert {model[:model], model[:effort]} == {"opus", "medium"}

    deep =
      standard ++ ["1.3 Edit `lib/c3.ex` for `fixture-x/FR-201/S1` {tier: deep} {tokens: 1000}"]

    root = repo!(Path.join(dir, "b"), %{"c" => change(deep)})
    review = ScriptedAgent.start([verdict("pass")])
    {{:ok, :converged, _}, _} = run_loop(root, ["c"], edits(3), review: review)
    assert [%{model: model}] = ScriptedAgent.requests(review)
    assert model[:model] == "sonnet"
  end

  @tag scenario: "coding-loop/FR-2157/S2"
  test "a product's tier table replaces the defaults it names, radius by radius", %{dir: dir} do
    config =
      ~s([tiers: [mechanical: [model: "haiku", effort: "low"], deep: [critical: [model: "opus", effort: "max"]]]])

    lines = [
      "1.1 Edit `lib/c1.ex` {tier: mechanical} {tokens: 1000}",
      "1.2 Edit `lib/c2.ex` {tier: deep} {tokens: 1000}"
    ]

    root =
      repo!(
        dir,
        %{
          "a" => change(lines, "critical"),
          "b" => change(["1.1 Edit `lib/c3.ex` for `fixture-x/FR-201/S1` {tier: deep}"])
        },
        config: config
      )

    {{:ok, :converged, _}, script} = run_loop(root, ["a"], edits(2))
    assert Enum.sort(launched(script)) == [{"haiku", "low"}, {"opus", "max"}]

    {{:ok, :converged, _}, script} = run_loop(root, ["b"], [%{write: %{"lib/c3.ex" => "ok"}}])
    assert launched(script) == [{"opus", "high"}]

    loaded = Config.load(root)
    assert Config.tier(loaded, :standard, :critical)[:model] == "sonnet"
    assert Config.tier(loaded, :gate, :critical) == :runner
  end

  test "config load refuses a tier entry with no model and a standard_reviewer on the standard model",
       %{dir: dir} do
    root = repo!(Path.join(dir, "a"), %{}, config: ~s([tiers: [deep: [effort: "high"]]]))
    assert_raise ArgumentError, ~r/tiers: \[deep:\]/, fn -> Config.load(root) end

    root =
      repo!(Path.join(dir, "b"), %{},
        config: ~s([models: [coder: "opus", fallback: "sonnet", standard_reviewer: "sonnet"]])
      )

    assert_raise ArgumentError, ~r/standard_reviewer/, fn -> Config.load(root) end
  end

  @tag scenario: "coding-loop/FR-2157/S3"
  test "a task of another tier ends the batch", %{dir: dir} do
    lines = [
      "1.1 Edit `lib/a.ex` {tier: mechanical} {tokens: 1000}",
      "1.2 Edit `lib/a.ex` {tier: mechanical} {tokens: 1000}",
      "2.1 Edit `lib/a.ex` {tier: standard} {tokens: 1000}",
      "2.2 Edit `lib/a.ex` {tier: mechanical} {tokens: 1000}"
    ]

    root =
      repo!(dir, %{"c" => change(lines)},
        config: ~s([batch_tasks: 6, tiers: [mechanical: [model: "sonnet", effort: "medium"]]])
      )

    steps = for i <- 1..4, do: %{write: %{"lib/a.ex" => "a #{i}"}}
    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], steps)

    sessions =
      events(loop, "turn")
      |> Enum.group_by(& &1.data["session"], &{&1.data["task"], &1.data["tier"]})
      |> Map.values()

    assert length(sessions) >= 3

    assert Enum.all?(sessions, fn s ->
             s |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> length() == 1
           end)

    assert [{"2.1", "standard"}] in sessions
  end

  @tag scenario: "coding-loop/FR-2157/S4"
  test "a standard task that failed twice across a restart runs on deep; --model moves neither the mechanical task nor the planner",
       %{dir: dir} do
    lines = [
      "1.1 Edit `lib/c1.ex` {tier: standard} {tokens: 1000}",
      "1.2 Edit `lib/c2.ex` {tier: mechanical} {tokens: 1000}"
    ]

    root = repo!(dir, %{"c" => change(lines)})

    Ash.create!(
      Event,
      %{
        repo_root: root,
        change: "c",
        task: "1.1",
        kind: "check_failed",
        data: %{"task" => "1.1", "tier" => "standard"}
      },
      action: :record
    )

    {{:ok, :converged, loop}, script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/c1.ex" => "RED 1"}},
          %{write: %{"lib/c1.ex" => "ok"}},
          %{write: %{"lib/c2.ex" => "ok"}}
        ],
        model: "sonnet"
      )

    assert launched(script) == [{"sonnet", "medium"}, {"opus", "high"}, {"haiku", "medium"}]

    assert [%{data: %{"model" => "opus", "from_model" => "sonnet", "tier" => "deep"}}] =
             Enum.filter(events(loop, "repair"), &(&1.data["tier"] == "deep"))

    plan = repo!(Path.join(dir, "plan"), %{"p" => unplanned()}, config: "[plan_approval: :human]")

    {_, script} =
      run_plan(plan, "p", [%{write: plan_files("p")}], model: "sonnet")

    assert [{"opus", "high"} | _] = launched(script)
  end

  @task_def %{
    "lib/mix/tasks/openspec.check.ex" => "defmodule Mix.Tasks.Openspec.Check do\nend\n"
  }

  defp gated(lines, radius),
    do:
      planned("status: approved\nland: whole\n", %{
        tasks: tasks(lines),
        radius: radius,
        spec: @spec_text,
        files: @task_def
      })

  defp green_gate(_argv, _dir), do: {"ok", 0}

  defp reviewed_on(root) do
    review = ScriptedAgent.start([verdict("pass")])

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"docs/c1.md" => "ok"}}],
        review: review,
        gate_command: &green_gate/2
      )

    assert [%{model: model}] = ScriptedAgent.requests(review)
    assert [%{data: %{"model" => recorded}}] = events(loop, "reviewed")
    assert recorded == model[:model]
    {model[:model], model[:effort]}
  end

  @gate_line "1.2 Run the gates {tier: gate}\n  Verify: `mix openspec.check` green."

  @tag scenario: "coding-loop/FR-2165/S1"
  test "a change of one mechanical and one gate task is reviewed on the light reviewer, sonnet at medium; a critical one keeps the standard reviewer",
       %{dir: dir} do
    lines = ["1.1 Edit `docs/c1.md` {tier: mechanical} {tokens: 1000}", @gate_line]

    root = repo!(Path.join(dir, "a"), %{"c" => gated(lines, "coupled")})
    assert reviewed_on(root) == {"sonnet", "medium"}

    root = repo!(Path.join(dir, "b"), %{"c" => gated(lines, "critical")})
    assert reviewed_on(root) == {"opus", "high"}
  end

  @tag scenario: ["coding-loop/FR-10143/S1", "coding-loop/FR-10144/S1"]
  test "the same tiers on a library file take the standard reviewer, opus at medium, with the diff stat",
       %{dir: dir} do
    lines = ["1.1 Edit `lib/c1.ex` {tier: mechanical} {tokens: 1000}", @gate_line]
    root = repo!(dir, %{"c" => gated(lines, "coupled")})
    review = ScriptedAgent.start([verdict("pass")])

    {{:ok, :converged, _}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok"}}],
        review: review,
        gate_command: &green_gate/2
      )

    assert [%{model: model, prompt: prompt}] = ScriptedAgent.requests(review)
    assert {model[:model], model[:effort]} == {"opus", "medium"}
    assert prompt =~ ~r/Files changed, [^\n]*left out:\s+lib\/c1\.ex\s+\| /
    assert prompt =~ "references/code-quality.md"
  end

  @tag scenario: "coding-loop/FR-10143/S2"
  test "a pass on two library files after one read is asked again; a pass after ten reads holds",
       %{dir: dir} do
    lines = ["1.1 Edit `lib/c1.ex` {tokens: 1000}", "1.2 Edit `lib/c2.ex` {tokens: 1000}"]
    root = repo!(dir, %{"c" => change(lines)})
    shallow = %{verdict("pass") | calls: [{1000, ["Read"]}]}
    review = ScriptedAgent.start([shallow, verdict("pass")])

    {{:ok, :converged, loop}, _} = run_loop(root, ["c"], edits(2), review: review)

    assert length(ScriptedAgent.requests(review)) == 2
    assert [%{data: %{"verdict" => "pass"}}] = events(loop, "reviewed")
  end

  @tag scenario: "coding-loop/FR-2165/S2"
  test "two mechanical tasks and one standard task keep the standard reviewer, opus at medium",
       %{dir: dir} do
    lines = [
      "1.1 Edit `lib/c1.ex` {tier: mechanical} {tokens: 1000}",
      "1.2 Edit `lib/c2.ex` {tier: mechanical} {tokens: 1000}",
      "1.3 Edit `lib/c3.ex` {tier: standard} {tokens: 1000}"
    ]

    root = repo!(dir, %{"c" => change(lines)})
    review = ScriptedAgent.start([verdict("pass")])
    {{:ok, :converged, _}, _} = run_loop(root, ["c"], edits(3), review: review)
    assert [%{model: model}] = ScriptedAgent.requests(review)
    assert {model[:model], model[:effort]} == {"opus", "medium"}
  end

  @tag scenario: "coding-loop/FR-2165/S3"
  test "a mechanical task that escalated and closed on the standard entry keeps the standard reviewer",
       %{dir: dir} do
    lines = [
      "1.1 Edit `lib/c1.ex` {tier: mechanical} {tokens: 1000}",
      "1.2 Edit `lib/c2.ex` {tier: mechanical} {tokens: 1000}"
    ]

    root = repo!(dir, %{"c" => change(lines)})
    review = ScriptedAgent.start([verdict("pass")])

    {{:ok, :converged, _}, script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/c1.ex" => "RED 1"}},
          %{write: %{"lib/c1.ex" => "RED 2"}},
          %{write: %{"lib/c1.ex" => "ok"}},
          %{write: %{"lib/c2.ex" => "ok"}}
        ],
        review: review
      )

    assert {"sonnet", "medium"} in launched(script)
    assert [%{model: model}] = ScriptedAgent.requests(review)
    assert {model[:model], model[:effort]} == {"opus", "medium"}
  end

  test "config load refuses a light reviewer on the mechanical entry's model and drops a default that would be",
       %{dir: dir} do
    root =
      repo!(Path.join(dir, "a"), %{},
        config: ~s([models: [coder: "opus", fallback: "sonnet", light_reviewer: "haiku"]])
      )

    assert_raise ArgumentError, ~r/light_reviewer/, fn -> Config.load(root) end

    root =
      repo!(Path.join(dir, "b"), %{},
        config: ~s([models: [coder: "opus", fallback: "haiku", mechanical: "sonnet"]])
      )

    assert Config.model(Config.load(root), :light_reviewer, :coupled) == nil

    root = repo!(Path.join(dir, "c"), %{})
    entry = Config.model(Config.load(root), :light_reviewer, :coupled)
    assert {entry[:model], entry[:effort]} == {"sonnet", "medium"}
  end
end
