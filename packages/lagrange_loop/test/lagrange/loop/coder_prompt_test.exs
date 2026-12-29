defmodule Lagrange.Loop.CoderPromptTest do
  # protects: the coder's first prompt invokes the product's skill with the
  # change and task before the handoff, falls back to built-in text as a
  # run event, every prompt's fixed text says the runner commits, and each
  # task commit is the shared task commit's message, made as the runner.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Log

  @spec_md """
  #### Scenario: a thing {#fixture-x/FR-009/S1}
  - **WHEN** a thing happens
  - **THEN** it is handled
  """

  defp change(skill?) do
    files =
      if skill?,
        do: %{
          ".claude/skills/openspec-apply-change/SKILL.md" =>
            "---\nname: openspec-apply-change\n---\n"
        },
        else: %{}

    body = "## 2. Work\n\n- [ ] 2.1 Handle the thing for `fixture-x/FR-009/S1`\n"
    %{"chg" => %{tasks: body, spec: @spec_md, files: files}}
  end

  @tag scenario: "coding-loop/FR-002/S2"
  test "the product's skill is invoked with the change and task before the handoff", %{dir: dir} do
    root = repo!(dir, change(true))
    {{:ok, :converged, _}, script} = run_loop(root, ["chg"], [%{write: %{"lib/a.ex" => "a"}}])
    [first] = ScriptedAgent.requests(script)
    {invoke, _} = :binary.match(first.prompt, "/openspec-apply-change chg 2.1")
    {handoff, _} = :binary.match(first.prompt, "## Handoff")
    assert invoke < handoff
    refute first.prompt =~ "Handle the thing"
  end

  @tag scenario: "coding-loop/FR-002/S3"
  test "with no skill the prompt holds the built-in task text and log shows the fallback", %{
    dir: dir
  } do
    root = repo!(dir, change(false), config: "[skills: [code: \"openspec-apply-change\"]]")
    {{:ok, :converged, loop}, script} = run_loop(root, ["chg"], [%{write: %{"lib/a.ex" => "a"}}])
    [first] = ScriptedAgent.requests(script)
    assert length(:binary.matches(first.prompt, "Handle the thing")) == 1
    assert length(:binary.matches(first.prompt, "{#fixture-x/FR-009/S1}")) == 1
    assert first.prompt =~ "## Handoff"
    refute first.prompt =~ "/openspec-apply-change"
    {:ok, log} = Log.text(root, String.slice(loop.id, 0, 8))
    assert log =~ "skill_fallback"
  end

  defp plugin_change(enabled?) do
    files = %{
      ".claude/settings.json" =>
        JSON.encode!(%{
          "extraKnownMarketplaces" => %{
            "kit" => %{"source" => %{"source" => "directory", "path" => "./market"}}
          },
          "enabledPlugins" => %{"loopkit@kit" => enabled?}
        }),
      "market/.claude-plugin/marketplace.json" =>
        JSON.encode!(%{
          "name" => "kit",
          "plugins" => [%{"name" => "loopkit", "source" => "./loopkit"}]
        }),
      "market/loopkit/.claude-plugin/plugin.json" =>
        JSON.encode!(%{"name" => "loopkit", "skills" => ["./extra/skills/"]}),
      "market/loopkit/extra/skills/openspec-apply-change/SKILL.md" =>
        "---\nname: openspec-apply-change\n---\n"
    }

    body = "## 2. Work\n\n- [ ] 2.1 Handle the thing for `fixture-x/FR-009/S1`\n"
    %{"chg" => %{tasks: body, spec: @spec_md, files: files}}
  end

  @tag scenario: "coding-loop/FR-002/S2"
  test "a skill an enabled plugin provides is invoked by its plugin-qualified name", %{dir: dir} do
    root = repo!(dir, plugin_change(true))
    {{:ok, :converged, _}, script} = run_loop(root, ["chg"], [%{write: %{"lib/a.ex" => "a"}}])
    [first] = ScriptedAgent.requests(script)
    assert first.prompt =~ "/loopkit:openspec-apply-change chg 2.1"
    refute first.prompt =~ "/openspec-apply-change chg"
    refute first.prompt =~ "Handle the thing"
  end

  @tag scenario: "coding-loop/FR-002/S3"
  test "a disabled plugin's skill is not present and the built-in text runs", %{dir: dir} do
    root = repo!(dir, plugin_change(false))
    {{:ok, :converged, _}, script} = run_loop(root, ["chg"], [%{write: %{"lib/a.ex" => "a"}}])
    [first] = ScriptedAgent.requests(script)
    assert first.prompt =~ "Handle the thing"
    refute first.prompt =~ "openspec-apply-change chg"
  end

  @tag scenario: "coding-loop/FR-002/S4"
  test "every prompt says the runner commits and git names the worktree with -C", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "RED"}},
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    wt = worktree(loop)
    requests = ScriptedAgent.requests(script)
    assert length(requests) == 3

    for r <- requests do
      assert r.prompt =~ "\nStop: The runner commits each task once its check passes"
      assert r.prompt =~ "one `-C` and its absolute path: `git -C #{wt} ...`"
    end

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    authors = git!(root, ["log", "--reverse", "--format=%an %s", "main..#{branch}"])
    [author, _] = String.split(git!(root, ["var", "GIT_AUTHOR_IDENT"]), " <", parts: 2)
    assert String.split(authors, "\n") == ["#{author} C 1.1", "#{author} C 1.2"]
  end

  @tag scenario: "coding-loop/FR-002/S4"
  test "each task commit carries the shared task commit message, written as the runner", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})

    # A commit-msg hook in the product records the actor each commit ran under.
    hooks = Path.join(dir, "hooks")
    actors = Path.join(dir, "actors")
    File.mkdir_p!(hooks)
    hook = Path.join(hooks, "commit-msg")
    File.write!(hook, "#!/bin/sh\nprintf '%s\\n' \"$GATEHOUSE_ACTOR\" >> '#{actors}'\n")
    File.chmod!(hook, 0o755)
    git!(root, ["config", "core.hooksPath", hooks])

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    shas = git!(root, ["rev-list", "--reverse", "main..#{branch}"]) |> String.split("\n")

    for {sha, task} <- Enum.zip(shas, [%{id: "1.1", text: "One"}, %{id: "1.2", text: "Two"}]) do
      body = git!(root, ["log", "-1", "--format=%B", sha])
      run = "Loop-Run: " <> String.slice(loop.id, 0, 8)
      assert body == String.trim(Gatehouse.OpenSpec.TaskCommit.message("c", task, [run]))
    end

    assert File.read!(actors) == "runner\nrunner\n"
  end

  @tag scenario: "verification/FR-1159/S3"
  test "every role's prompt names the lane protocol" do
    for role <- [:coder, :planner, :reviewer] do
      lines = Lagrange.Loop.RolePrompt.lines(%Lagrange.Loop.RolePrompt{role: role, change: "c"})
      assert {:protocol, "Follow `lagrange-lane-protocol`."} in lines
    end
  end

  @tag scenario: "coding-loop/FR-480/S1"
  test "the coder's prompt names the affected tests and leaves the gate to the runner", %{
    dir: dir
  } do
    root = repo!(dir, change(false))
    {{:ok, :converged, _}, script} = run_loop(root, ["chg"], [%{write: %{"lib/a.ex" => "a"}}])
    [first] = ScriptedAgent.requests(script)
    system = Lagrange.Loop.Prompt.system()

    for text <- [first.prompt, system] do
      # A `Bad:` line is a counter-example (FR-483), not an instruction.
      told = text |> String.split("\n") |> Enum.reject(&String.starts_with?(&1, "Bad:"))
      told = Enum.join(told, "\n")
      assert told =~ "mix lagrange.focus"
      refute told =~ "gatehouse.affected"
      assert told =~ "the runner's check after the turn is the task's proof"
      refute told =~ "mix precommit"
      refute told =~ "mix prepush"
      refute told =~ "mix gatehouse.run"
    end
  end

  @golden Path.expand("../../fixtures/loop/prompts/coder_system.txt", __DIR__)

  @tag scenario: "coding-loop/FR-483/S1"
  test "the rendered system prompt matches its golden file" do
    assert Lagrange.Loop.Prompt.system() == File.read!(@golden)
  end

  @tag scenario: "coding-loop/FR-483/S2"
  test "the system prompt holds the three tagged blocks, each with its example pair" do
    system = Lagrange.Loop.Prompt.system()
    blocks = Regex.scan(~r/^<([a-z_]+)>\n(.*?)\n<\/\1>$/ms, system, capture: :all_but_first)
    assert Enum.map(blocks, &hd/1) == ["use_parallel_tool_calls", "finish_the_turn", "long_jobs"]
    assert length(Regex.scan(~r/^<[a-z_]+>$/m, system)) == 3

    for [name, body] <- blocks do
      lines = String.split(body, "\n")
      assert length(lines) in 3..6, name
      assert Enum.count(lines, &String.starts_with?(&1, "Good: ")) == 1, name
      assert Enum.count(lines, &String.starts_with?(&1, "Bad: ")) == 1, name
    end

    body = Map.new(blocks, fn [name, body] -> {name, body} end)
    assert body["use_parallel_tool_calls"] =~ "do not depend on each other"

    assert body["finish_the_turn"] =~
             ~r/Good: mix lagrange\.focus test\/a_test\.exs.*closing note/

    assert body["finish_the_turn"] =~ ~r/Bad: mix precommit; sleep/
    assert body["finish_the_turn"] =~ "mix gatehouse.step source_rules"
    assert body["long_jobs"] =~ ~r/Good: .*with timeout \d+/
    assert body["long_jobs"] =~ ~r/Bad: .*run_in_background.*until .*sleep/
    assert body["long_jobs"] =~ "runner's gate"
    assert body["long_jobs"] =~ "Never wait on a gate in a turn"
    refute system =~ "gatehouse.heavy"
    refute system =~ ~r/completion notice/i
  end

  @tag scenario: "coding-loop/FR-777/S1"
  test "the system prompt names the kinds of blocker and what is never one" do
    system = Lagrange.Loop.Prompt.system()
    assert system =~ "set `blocked` to an object with its `kind`"

    for kind <- Lagrange.Loop.Blocked.kinds(), do: assert(system =~ "`#{kind}`", kind)

    assert system =~ "an escalation, the only kinds that ask a person"
    assert system =~ "Any other kind is refused: decide with the best practice"
    refute system =~ "`needs_person`"
    refute system =~ "`missing_machine`"

    assert system =~ "These are never blockers: a gate queued behind another run"
    assert system =~ "an edit to a test file that this change's tasks or contract declare"
    refute system =~ "set `blocked` to that blocker"
  end

  test "the system prompt names each source rule coders break, each with its fix" do
    system = Lagrange.Loop.Prompt.system()
    assert system =~ "The gate's `source_rules` step refuses these rules in what you add"

    rows = Regex.scan(~r/^- ((?:`\w+`(?:, )?)+): (\S.*)$/m, system, capture: :all_but_first)

    named =
      for [names, _fix] <- rows,
          [name] <- Regex.scan(~r/`(\w+)`/, names, capture: :all_but_first),
          do: name

    assert named ==
             ~w(sleep polls sync_no_reason sandbox async_modules_alone async_commit new_exports read_then_filter raw_ecto)

    assert Enum.all?(rows, fn [_names, fix] -> String.length(fix) in 20..160 end)
  end

  @tag scenario: "coding-loop/FR-777/S2"
  test "the blocker text keeps the three tagged blocks and the gate words out" do
    system = Lagrange.Loop.Prompt.system()
    blocks = Regex.scan(~r/^<([a-z_]+)>\n(.*?)\n<\/\1>$/ms, system, capture: :all_but_first)
    assert Enum.map(blocks, &hd/1) == ["use_parallel_tool_calls", "finish_the_turn", "long_jobs"]
    assert length(Regex.scan(~r/^<[a-z_]+>$/m, system)) == 3

    told =
      system
      |> String.split("\n")
      |> Enum.reject(&String.starts_with?(&1, "Bad:"))
      |> Enum.join("\n")

    assert told =~ "the runner's check after the turn is the task's proof"
    assert told =~ "end the turn: the runner gates your task's commit after it"
    refute told =~ "mix precommit"
    refute told =~ "mix prepush"
    refute told =~ "mix gatehouse.run"
  end

  @tag scenario: "coding-loop/FR-1661/S1"
  test "long_jobs names the one focused test command" do
    [body] =
      Regex.run(~r/^<long_jobs>\n(.*?)\n<\/long_jobs>$/ms, Lagrange.Loop.Prompt.system(),
        capture: :all_but_first
      )

    [told | _] = String.split(body, "\n")
    assert told =~ "Run focused tests with `mix lagrange.focus PATH[:LINE] ...`"
    assert told =~ "never a bare `mix test`"
    assert told =~ "on the gate host first, and here only on an overflow"
    assert body =~ ~r/^Good: Bash `mix lagrange\.focus [^`]+_test\.exs` with timeout \d+$/m
    assert Mix.Task.get("lagrange.focus") == Mix.Tasks.Lagrange.Focus
  end

  @tag subject: "Lagrange.Loop.Prompt.system/2"
  test "the system prompt carries the six-line code economy checklist" do
    [_, list] =
      String.split(Lagrange.Loop.Prompt.system(), "Code economy, which the reviewer blocks:\n")

    items = list |> String.split("\n") |> Enum.take_while(&String.starts_with?(&1, "- "))

    assert length(items) == 6

    for word <- ~w(filter loop growing Aggregates lagrange.where dead) do
      assert Enum.any?(items, &(&1 =~ word)), word
    end
  end

  @tag subject: "Lagrange.Loop.Prompt.system/2"
  test "the system prompt carries the four fix rules" do
    [_, list] =
      String.split(
        Lagrange.Loop.Prompt.system(),
        "Fix rules, which the reviewer refuses when broken:\n"
      )

    items = list |> String.split("\n") |> Enum.take_while(&String.starts_with?(&1, "- R"))

    assert Enum.map(items, &String.slice(&1, 0, 4)) == ["- R1", "- R2", "- R3", "- R4"]

    for word <- ["invariant", "live check", "gatehouse.tier --points", "platform command"] do
      assert Enum.any?(items, &(&1 =~ word)), word
    end
  end
end
