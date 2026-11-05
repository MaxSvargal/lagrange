defmodule Lagrange.Loop.CoderPromptTest do
  # protects: the coder's first prompt invokes the product's skill with the
  # change and task before the handoff, falls back to built-in text as a
  # run event, and every prompt's fixed text says the runner commits.
  use Lagrange.Loop.Case, async: false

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
    assert first.prompt =~ "Handle the thing"
    assert first.prompt =~ "{#fixture-x/FR-009/S1}"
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
    authors = git!(root, ["log", "--format=%an %s", "main..#{branch}"]) |> String.split("\n")
    assert length(authors) == 2
    assert Enum.all?(authors, &(&1 =~ ~r/^Loop c: task/))
  end
end
